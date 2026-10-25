class ClientOrganization < ApplicationRecord
  has_many :organization_memberships

  enum :status, { active: "active", inactive: "inactive", archived: "archived" }, validate: true

  normalizes :country, with: ->(country) { country.strip.upcase }

  before_validation :default_currency_from_country, on: :create

  validates :name, presence: true
  validates :country, format: { with: /\A[A-Z]{2}\z/ }
  validates :default_currency, inclusion: { in: %w[ NZD USD ] }

  private
    # A-03: New Zealand clients default to NZD, everyone else to USD.
    def default_currency_from_country
      self.default_currency = country == "NZ" ? "NZD" : "USD" if default_currency.blank? && country.present?
    end
end
