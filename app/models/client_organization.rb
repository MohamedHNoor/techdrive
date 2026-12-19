class ClientOrganization < ApplicationRecord
  OPTIONAL_DETAILS = %i[ phone address_line1 address_line2 city region postal_code tax_identifier notes ].freeze

  # Records are archived, never deleted, so there is no `dependent:` option.
  has_many :organization_memberships
  # Drafted from the overview's Proposals tab (feature 21b).
  has_many :proposals
  # Leads converted into this organisation (feature 23); several may share one.
  has_many :leads

  enum :status, { active: "active", inactive: "inactive", archived: "archived" }, validate: true

  scope :current, -> { where(status: %w[ active inactive ]) }
  scope :name_order, -> { order(Arel.sql("lower(name)"), :id) }
  # Adds `contacts_count`, the organisation's active memberships, in the same query.
  scope :with_contacts_count, -> {
    select(arel_table[Arel.star], Arel.sql(<<~SQL.squish))
      (SELECT count(*) FROM organization_memberships m
        WHERE m.client_organization_id = client_organizations.id AND m.deactivated_at IS NULL) AS contacts_count
    SQL
  }

  normalizes :name, with: ->(name) { name.strip }
  normalizes :country, with: ->(country) { country.strip.upcase }
  normalizes :billing_email, with: ->(email) { email.strip.downcase.presence }
  normalizes(*OPTIONAL_DETAILS, with: ->(value) { value.strip.presence })

  # After validation, so a refused form keeps "Based on country" (F-36).
  before_create :default_currency_from_country

  validates :name, presence: true, length: { maximum: 150 }
  validates :country, presence: true
  validates :country, inclusion: { in: Country.codes, message: "must be chosen from the list" }, allow_blank: true
  validates :default_currency, inclusion: { in: Currency::CODES }, unless: -> { new_record? && default_currency.blank? }
  validates :billing_email, length: { maximum: 255 }, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validates :notes, length: { maximum: 5_000 }
  validate :status_matches_archived_at

  # Archive and restore are the only way in or out of `archived`. Each changes nothing when already done.
  def archive! = archived? || update!(status: "archived", archived_at: Time.current)
  def restore! = !archived? || update!(status: "active", archived_at: nil)

  def country_name = Country.name_for(country)

  private
    # A-03: New Zealand clients default to NZD, everyone else to USD.
    def default_currency_from_country
      self.default_currency = Currency.default_for(country) if default_currency.blank?
    end

    # Refuses a status sent from a form that would archive or restore the record without its date.
    def status_matches_archived_at
      errors.add(:status, "is changed with Archive and Restore") if archived? != archived_at.present?
    end
end
