# A sales lead (docs/database-schema.md §3). Phase 2 stores website enquiries
# from /contact. Feature 18 lists, searches and annotates every lead. Feature
# 19a moves leads through the pipeline, asks a reason for Lost and archives
# them; each of those goes on the activity timeline. Feature 19b assigns a lead
# to one staff member, which goes on the timeline too. Feature 20 adds
# follow-ups, and feature 21b drafts proposals for a lead. Feature 23 converts
# a Won lead into a client once (Crm::LeadConversion); a converted lead stays
# Won, as the leads_converted_check constraint requires.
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
  LOST_REASON_LENGTH = 300
  RESTORE_FIRST = "Restore this lead before changing its stage.".freeze
  RESTORE_BEFORE_ASSIGNING = "Restore this lead before assigning it.".freeze
  CONVERTED_STAYS_WON = "A converted lead stays Won.".freeze

  belongs_to :service, optional: true
  belongs_to :assigned_to, class_name: "User", optional: true
  # Set once, by Crm::LeadConversion (feature 23), and never cleared.
  belongs_to :client_organization, optional: true
  belongs_to :converted_by, class_name: "User", optional: true
  has_many :lead_activities
  has_many :follow_ups
  has_many :proposals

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
  # NUL characters are removed because Postgres refuses them in text.
  normalizes :lost_reason, with: ->(value) { value.delete("\0").strip.presence }

  before_validation :apply_service_choice, if: -> { service_choice.present? }
  before_validation :record_consent, if: -> { consent && consent_given_at.nil? }

  validates :contact_name, presence: true, length: { maximum: 100 }
  validates :email, presence: true, length: { maximum: 255 }
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validates :company_name, length: { maximum: 150 }
  validates :country, presence: true
  validates :country, inclusion: { in: Country.codes, message: "must be chosen from the list" }, allow_blank: true
  validates :description, presence: true, length: { maximum: 5_000 }
  # A lead has a reason exactly while it is Lost, as the leads_lost_reason_check constraint requires.
  validates :lost_reason, presence: true, length: { maximum: LOST_REASON_LENGTH }, if: :stage_lost?
  validates :lost_reason, absence: true, unless: :stage_lost?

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
  # Checked only when the assignee changes, so deactivating someone later
  # doesn't make their leads invalid.
  validate :assignee_assignable, if: -> { will_save_change_to_assigned_to_id? && assigned_to_id.present? }

  # Website enquiries for the admin list, newest first.
  scope :enquiries, -> { source_website.order(created_at: :desc) }

  # Archived leads leave the pipeline and the lead list (feature 19a).
  scope :current, -> { where(archived_at: nil) }
  scope :archived, -> { where.not(archived_at: nil) }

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
  def archived? = archived_at.present?
  def converted? = converted_at.present?

  # Only a current Won lead that isn't converted yet can be converted (owner decision, 2026-12-18).
  def convertible? = stage_won? && !archived? && !converted?

  # Who can be given a follow-up on this lead (feature 20): exactly the people
  # who can open it, that is, the active lead managers and the lead's assignee.
  def follow_up_assignees
    User.assignable.where("staff_memberships.role = 'admin' OR staff_memberships.can_manage_leads OR users.id = ?", assigned_to_id)
  end

  # Moves the lead to another stage and records the move on the timeline, both
  # under a row lock, so two people moving the same lead write one entry each.
  # Lost keeps the given reason; any other stage clears it. Returns true when
  # the lead moved or was already there, and false with errors for an archived
  # or converted lead or a missing or too long reason.
  def change_stage(to, by:, lost_reason: nil)
    with_lock do
      # The lock reloads the lead, so its attributes are only set from here on.
      if archived?
        errors.add(:base, RESTORE_FIRST)
        next false
      end
      next true if stage == to

      if converted?
        errors.add(:base, CONVERTED_STAYS_WON)
        next false
      end

      from = stage
      self.stage = to
      self.lost_reason = (lost_reason if to == "lost")
      next false unless save

      lead_activities.create!(kind: "stage_change", actor: by, occurred_at: Time.current,
                              metadata: { "from" => from, "to" => to }, body: self.lost_reason)
      true
    end
  end

  # Assigns the lead to a staff member, or unassigns it with nil, and records
  # the change on the timeline, both under a row lock. The names are copied
  # into the entry, so the timeline needs no user lookups. Returns true when
  # the assignee changed or already matched, and false with errors for an
  # archived lead or someone who can't be assigned.
  def assign(to, by:)
    with_lock do
      # The lock reloads the lead, so its attributes are only set from here on.
      if archived?
        errors.add(:base, RESTORE_BEFORE_ASSIGNING)
        next false
      end
      next true if assigned_to_id == to&.id

      from = assigned_to
      self.assigned_to = to
      next false unless save

      lead_activities.create!(kind: "assignment", actor: by, occurred_at: Time.current,
                              metadata: { "from_id" => from&.id, "from_name" => from&.name,
                                          "to_id" => to&.id, "to_name" => to&.name })
      true
    end
  end

  # Archiving takes the lead off the pipeline and the lead list; restoring
  # brings it back. Each records itself on the timeline, and repeating either
  # changes nothing.
  def archive!(by:) = set_archived(Time.current, event: "archived", by: by)
  def restore!(by:) = set_archived(nil, event: "restored", by: by)

  private
    def set_archived(time, event:, by:)
      with_lock do
        next if archived? == time.present?

        update!(archived_at: time)
        lead_activities.create!(kind: "system", actor: by, occurred_at: Time.current, metadata: { "event" => event })
      end
    end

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

    def assignee_assignable
      errors.add(:assigned_to, "must be an active staff member") unless User.assignable.exists?(id: assigned_to_id)
    end
end
