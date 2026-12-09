# A sales lead (docs/database-schema.md §3). Phase 2 stores website enquiries
# from /contact. Feature 18 lists, searches and annotates every lead; feature 19
# adds assignment and the pipeline.
#
# The enums are prefixed: an unprefixed `stage` would define a `Lead.new`
# scope, and an unprefixed `source` would redefine the `email?` attribute query.
class Lead < ApplicationRecord
  # Identifies the consent wording on the enquiry form; change it with the wording.
  CONSENT_VERSION = "2026-12-07".freeze
  NOT_SURE = "not_sure".freeze
  NOT_SURE_LABEL = "Not sure yet".freeze
  TIMELINE_LABELS = { "asap" => "As soon as possible", "1_3_months" => "In 1 to 3 months",
                      "3_6_months" => "In 3 to 6 months", "flexible" => "I'm flexible" }.freeze
  STAGES = %w[ new contacted qualified proposal_sent negotiation won lost ].freeze
  SOURCES = %w[ website referral email phone social other ].freeze

  belongs_to :service, optional: true
  has_many :lead_activities

  enum :stage, STAGES.index_by(&:itself), prefix: true, validate: true
  enum :source, SOURCES.index_by(&:itself), prefix: true, validate: true
  enum :timeline, TIMELINE_LABELS.keys.index_by(&:itself), prefix: true, validate: { allow_nil: true }

  # Form-only answers: the chosen service (a published service's id, or
  # NOT_SURE) and the consent checkbox. Neither is stored as given.
  attribute :service_choice, :string
  attribute :consent, :boolean

  normalizes :contact_name, :description, with: ->(value) { value.strip }
  normalizes :email, with: ->(value) { value.strip.downcase }
  normalizes :company_name, with: ->(value) { value.strip.presence }
  normalizes :country, with: ->(value) { value.strip.upcase }

  before_validation :apply_service_choice, if: -> { service_choice.present? }
  before_validation :record_consent, if: -> { consent && consent_given_at.nil? }

  validates :contact_name, presence: true, length: { maximum: 100 }
  validates :email, presence: true, length: { maximum: 255 }
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validates :company_name, length: { maximum: 150 }
  validates :country, presence: true
  validates :country, inclusion: { in: Country.codes, message: "must be chosen from the list" }, allow_blank: true
  validates :description, presence: true, length: { maximum: 5_000 }

  # A website enquiry answers every question on the form and consents to being
  # stored. The form-only answers exist only when the enquiry is created, and
  # consenting records the time and version, so those are checked afterwards.
  with_options if: :source_website? do
    validates :timeline, presence: true
    validates :consent_given_at, :consent_version, presence: true, on: :update
    validates :service_choice, presence: true, on: :create
    validates :consent, acceptance: { accept: true, allow_nil: false, message: "is needed so we can reply" }, on: :create
    validates :consent_version, inclusion: { in: [ CONSENT_VERSION ] }, allow_nil: true, on: :create
  end
  validate :service_choice_offered, if: -> { service_choice.present? }

  # Website enquiries for the admin list, newest first.
  scope :enquiries, -> { source_website.order(created_at: :desc) }

  # The admin lead list (feature 18). Search matches the term literally, so
  # `%` and `_` are not wildcards; dates are whole days in the app's time zone.
  scope :newest_first, -> { order(created_at: :desc, id: :desc) }
  scope :search, ->(term) {
    pattern = "%#{sanitize_sql_like(term)}%"
    where("leads.contact_name ILIKE :pattern OR leads.email ILIKE :pattern OR leads.company_name ILIKE :pattern",
          pattern: pattern)
  }
  scope :received_from, ->(date) { where(created_at: date.in_time_zone.beginning_of_day..) }
  scope :received_until, ->(date) { where(created_at: ..date.in_time_zone.end_of_day) }

  def timeline_label = TIMELINE_LABELS[timeline]

  # The activity timeline on the lead's page, newest first, each entry's actor
  # loaded with one query.
  def activity_timeline = lead_activities.includes(:actor).newest_first
  def country_name = Country.name_for(country)

  private
    # The service's name is copied, so the lead still reads right if the
    # service is renamed or deleted later.
    def apply_service_choice
      if service_choice == NOT_SURE
        self.service = nil
        self.service_label = NOT_SURE_LABEL
      else
        self.service = Service.published.find_by(id: service_choice)
        self.service_label = service&.name
      end
    end

    def record_consent
      self.consent_given_at = Time.current
      self.consent_version = CONSENT_VERSION
    end

    def service_choice_offered
      errors.add(:service_choice, "must be chosen from the list") if service_choice != NOT_SURE && service.nil?
    end
end
