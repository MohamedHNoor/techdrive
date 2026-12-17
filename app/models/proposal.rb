# A proposal to a lead or a client organisation (docs/database-schema.md §4,
# A-08). Feature 21b drafts them with every PRD §7 field and priced lines;
# feature 21c adds the milestone schedule. Before every save the model works
# out each line's amount, the subtotal, the tax and the total from the lines
# it keeps, then each milestone's amount, so no amount is ever taken from a
# form. Tax is one rate and label per proposal, applied to each line and
# rounded half up per line (docs/architecture.md, rounding drift). The
# schedule splits the total, tax included, by percentage or by fixed amount,
# and must add up to it exactly (ADR-031). Feature 22a issues them:
# Crm::ProposalIssuance numbers the proposal and stores the snapshot of its
# terms, after which nothing about it can change (ADR-013). Feature 22b emails
# the recipient a signed review link (OD-06); its first use marks the proposal viewed.
# Feature 22c lets the recipient accept or reject it there, once
# (Crm::ProposalAcceptance), which closes the link; the terms stay as issued.
# Feature 22d expires one still waiting after its expiry date
# (ProposalExpiryJob), and staff revise one that wasn't accepted into a new
# draft linked by revision_of (Crm::ProposalRevision); issuing that revision
# closes an original still open, so the recipient has one live link.
class Proposal < ApplicationRecord
  # A storage guard, not a business limit: one trillion in cents, so oversized
  # input is a validation error rather than a bigint overflow.
  MAX_AMOUNT_CENTS = 100_000_000_000_000
  BILLING_MODELS = %w[ fixed_price milestone hourly ].freeze
  TITLE_LENGTH = 150
  RECIPIENT_NAME_LENGTH = 100
  EMAIL_LENGTH = 255
  TEXT_LENGTH = 10_000
  TERMS_LENGTH = 20_000
  TAX_LABEL_LENGTH = 50
  TAX_RATE_FORMAT = /\A\d{1,3}(\.\d{1,2})?\z/
  RESTORE_LEAD = "Restore this lead before drafting or editing its proposals.".freeze
  RESTORE_CLIENT = "Restore this client before drafting or editing its proposals.".freeze
  MILESTONE_SPLITS = %w[ percentage amount ].freeze
  FULL_SCHEDULE_BPS = 10_000
  NEEDS_EXPIRY = "Add an expiry date before issuing.".freeze
  EXPIRY_PASSED = "Change the expiry date to today or later before issuing.".freeze
  NEEDS_LINE = "Add at least one line item before issuing.".freeze
  ISSUED = "An issued proposal can't be changed.".freeze
  ORIGINAL_ACCEPTED = "The original proposal %s has been accepted, so this revision can't be issued.".freeze
  # What an issued proposal may still change: later sub-features add the
  # columns of their own status changes.
  CHANGEABLE_AFTER_ISSUE = %w[ status first_viewed_at accepted_at rejected_at expired_at updated_at ].freeze
  # OD-06: the review link works for this long, or until the expiry date if that is sooner.
  REVIEW_LINK_LIFETIME = 30.days

  belongs_to :lead, optional: true
  belongs_to :client_organization, optional: true
  belongs_to :created_by, class_name: "User"
  # The scope stops Rails finding the inverse itself, so it is named.
  has_many :proposal_items, -> { order(:position) }, inverse_of: :proposal
  # A line left completely blank is ignored. Rails finds a line's id only
  # among this proposal's lines, so another proposal's id is RecordNotFound.
  accepts_nested_attributes_for :proposal_items, allow_destroy: true, reject_if: :all_blank
  has_many :proposal_milestones, -> { order(:position) }, inverse_of: :proposal
  # The same for milestones: blank ones are ignored, and ids resolve only here.
  accepts_nested_attributes_for :proposal_milestones, allow_destroy: true, reject_if: :all_blank
  # The issued PDF, rendered from the snapshot by GenerateDocumentPdfJob and
  # served only through the authorized download (ADR-017). Private storage.
  has_one_attached :pdf
  # The recipient's decision, once made (feature 22c).
  has_one :proposal_acceptance
  # The proposal this draft was copied from, and the one copied from this
  # (feature 22d). A unique index allows one revision per proposal.
  belongs_to :revision_of, class_name: "Proposal", optional: true, inverse_of: :revision
  has_one :revision, class_name: "Proposal", foreign_key: :revision_of_id, inverse_of: :revision_of

  enum :billing_model, BILLING_MODELS.index_by(&:itself), prefix: true, validate: { allow_nil: true }
  # Every PRD status. Expired is final, as accepted and rejected are.
  enum :status, { draft: "draft", sent: "sent", viewed: "viewed", accepted: "accepted", rejected: "rejected", expired: "expired" },
       validate: true

  # The recipient's signed review link. The embedded value stays true from
  # sent to viewed and turns false once a later status closes the review, which
  # kills every outstanding link (docs/architecture.md, token leakage).
  generates_token_for :review, expires_in: REVIEW_LINK_LIFETIME do
    sent? || viewed?
  end

  # NUL characters are removed because Postgres refuses them in text.
  normalizes :title, :recipient_name, with: ->(value) { value.delete("\0").strip }
  normalizes :recipient_email, with: ->(value) { value.delete("\0").strip.downcase }
  normalizes :scope, :deliverables, :timeline, :payment_terms, :terms_and_conditions, :tax_label,
             with: ->(value) { value.delete("\0").strip.presence }

  before_validation :calculate_totals
  before_validation :calculate_schedule

  validates :title, presence: true, length: { maximum: TITLE_LENGTH }
  validates :recipient_name, presence: true, length: { maximum: RECIPIENT_NAME_LENGTH }
  validates :recipient_email, presence: true, length: { maximum: EMAIL_LENGTH }
  validates :recipient_email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validates :scope, :deliverables, :timeline, :payment_terms, length: { maximum: TEXT_LENGTH }
  validates :terms_and_conditions, length: { maximum: TERMS_LENGTH }
  validates :billing_model, presence: true
  validates :currency, inclusion: { in: Currency::CODES, message: "must be NZD or USD" }
  validate :tax_rate_valid
  validates :tax_label, length: { maximum: TAX_LABEL_LENGTH }
  validates :tax_label, presence: { message: "is needed with a tax rate" }, if: :tax_rate_bps
  validates :tax_label, absence: { message: "needs a tax rate" }, if: -> { tax_rate_bps.nil? && @tax_rate_percent.blank? }
  # Years 1 to 9999 only, as the form's min and max also say, so a crafted
  # year never reaches Postgres (the lesson of F-42).
  validates :expires_on, comparison: { greater_than_or_equal_to: Date.new(1), less_than_or_equal_to: Date.new(9999, 12, 31),
                                       message: "must be a real date" }, allow_nil: true
  validates :total_cents, numericality: { less_than_or_equal_to: MAX_AMOUNT_CENTS, message: "is too large" }
  validate :party_present
  # Only drafts: archiving a lead or client later never makes an issued proposal invalid.
  validate :party_current, if: :draft_in_database?
  validates :milestone_split, inclusion: { in: MILESTONE_SPLITS, message: "must be Percentage or Fixed amount" }
  validate :schedule_valid
  validate :issued_terms_unchanged
  validate :issuable, on: :issue

  scope :newest_first, -> { order(updated_at: :desc, id: :desc) }

  # An unsaved draft for a lead or a client organisation. A lead's draft is
  # addressed to the lead's contact; an organisation's starts with no
  # recipient. The currency follows A-03, and staff can change it.
  def self.draft_for(party, created_by:)
    case party
    when Lead
      new(lead: party, recipient_name: party.contact_name, recipient_email: party.email,
          currency: Currency.default_for(party.country), created_by: created_by)
    when ClientOrganization
      new(client_organization: party, currency: party.default_currency, created_by: created_by)
    else
      raise ArgumentError, "a proposal is for a lead or a client organisation, not #{party.class}"
    end
  end

  # Exact basis points for a percentage such as "12.5", or nil when it isn't
  # one from 0 to 100 with at most two decimals.
  def self.parse_basis_points(text)
    return unless text.match?(TAX_RATE_FORMAT)

    whole, fraction = text.split(".")
    basis_points = Integer(whole, 10) * 100 + Integer(fraction.to_s.ljust(2, "0"), 10)
    basis_points if basis_points <= 10_000
  end

  # Basis points as a percentage without trailing zeros: "15", "12.5", "15.25".
  def self.format_basis_points(basis_points)
    whole, hundredths = basis_points.divmod(100)
    hundredths.zero? ? whole.to_s : format("%d.%02d", whole, hundredths).delete_suffix("0")
  end

  # The proposal a review link opens, or nil when the token is bad or expired,
  # or the proposal is no longer open for review.
  def self.find_for_review(token)
    find_by_token_for(:review, token)&.then { it if it.open_for_review? }
  end

  # Sent or viewed, up to and including its expiry date in the app time zone,
  # as issuing accepts an expiry of today.
  def open_for_review? = (sent? || viewed?) && expires_on >= Date.current

  # Whether staff may copy it into a new draft: issued and not accepted (owner
  # decision, 2026-12-16). Whether it already has a revision is separate.
  def revisable? = sent? || viewed? || rejected? || expired?

  # The recipient's first view (OD-06 step 3). The lock reloads the row, so
  # of two views at once only the first moves the proposal and is audited.
  def record_first_view
    with_lock do
      next unless sent?

      update!(status: "viewed", first_viewed_at: Time.current)
      AuditLog.record!(action: "proposal.viewed", actor_label: "recipient", auditable: self, client_organization:,
                       metadata: { "number" => number })
    end
  end

  # Saves the form's changes under a row lock, so two saves of one draft run
  # one after the other and the stored totals always match the stored lines.
  # A proposal issued in the meantime is refused, unchanged.
  def update_draft(attributes)
    with_lock do
      # The lock reloads the proposal, so its attributes are only set from here on.
      unless draft?
        errors.add(:base, ISSUED)
        next false
      end
      assign_attributes(attributes)
      save
    end
  end

  # Whether the stored row is still a draft, whatever has been assigned since.
  # The issuing save itself counts as a draft, so it may set the issue columns.
  def draft_in_database? = status_in_database == "draft"

  def party = lead || client_organization
  def party_archived? = lead ? lead.archived? : client_organization&.archived?

  # The lines that will be saved: not removed in the form.
  def kept_items = proposal_items.reject(&:marked_for_destruction?)

  # The milestones that will be saved, in form order.
  def kept_milestones = proposal_milestones.reject(&:marked_for_destruction?)

  # How the schedule splits the total: the choice made in the form, or for a
  # saved schedule "amount" when its milestones have no percentage. Percentage
  # is the default, so a proposal with no milestones reads "percentage".
  def milestone_split
    return @milestone_split if defined?(@milestone_split)

    milestones = kept_milestones
    milestones.any? && milestones.all? { it.persisted? && it.percentage_bps_in_database.nil? } ? "amount" : "percentage"
  end

  def milestone_split=(value)
    @milestone_split = value.to_s
  end

  # The tax rate as the form shows it: the text typed, or the saved rate as a
  # percentage ("15", "12.5", "15.25").
  def tax_rate_percent
    return @tax_rate_percent if defined?(@tax_rate_percent)

    self.class.format_basis_points(tax_rate_bps) if tax_rate_bps
  end

  def tax_rate_percent=(value)
    @tax_rate_percent = value.to_s.strip
    self.tax_rate_bps = @tax_rate_percent.empty? ? nil : self.class.parse_basis_points(@tax_rate_percent)
  end

  private
    # Lines are numbered in the order they are shown. A line whose quantity or
    # unit amount is invalid has no amount and fails validation, so it is left
    # out of the totals here.
    def calculate_totals
      lines = kept_items
      lines.each.with_index(1) do |item, position|
        item.position = position
        item.calculate_amount
      end
      amounts = lines.filter_map(&:amount_cents)
      self.subtotal_cents = amounts.sum
      self.tax_cents = tax_rate_bps ? amounts.sum { Rounding.half_up(Rational(it * tax_rate_bps, 10_000)) } : 0
      self.total_cents = subtotal_cents + tax_cents
    end

    # Milestones are numbered in the order they are shown. By percentage, each
    # amount is its share of the total rounded half up, and when the shares
    # make exactly 100% the last milestone takes the remainder instead, so the
    # amounts add up to the total. By fixed amount, each amount is the one
    # typed and no percentage is kept. A milestone with an invalid value has
    # no amount and fails validation.
    def calculate_schedule
      milestones = kept_milestones
      milestones.each.with_index(1) { |milestone, position| milestone.position = position }

      if milestone_split == "amount"
        milestones.each do |milestone|
          milestone.percentage_bps = nil
          milestone.amount_cents = (milestone.entered_amount_cents if milestone.amount_given?)
        end
      elsif milestones.all?(&:percentage_given?)
        milestones.each { it.amount_cents = Rounding.half_up(Rational(total_cents * it.percentage_bps, 10_000)) }
        if milestones.any? && milestones.sum(&:percentage_bps) == FULL_SCHEDULE_BPS
          milestones.last.amount_cents = total_cents - milestones[0...-1].sum(&:amount_cents)
        end
      else
        milestones.each { it.amount_cents = nil }
      end
    end

    # The schedule as a whole, checked once every milestone's own value is
    # valid, so a typo is reported once rather than as a wrong sum too.
    def schedule_valid
      milestones = kept_milestones
      return if milestones.empty?

      if billing_model_hourly?
        errors.add(:billing_model, "can't be Hourly while there are milestones. Remove them, or choose another billing model.")
      elsif milestone_split == "amount"
        if milestones.all?(&:amount_given?) && milestones.sum(&:amount_cents) != total_cents
          errors.add(:milestone_amounts, "must add up to the proposal total.")
        end
      elsif milestone_split == "percentage" && milestones.all?(&:percentage_given?)
        sum = milestones.sum(&:percentage_bps)
        if sum != FULL_SCHEDULE_BPS
          errors.add(:milestone_percentages, "must add up to 100%. They add up to #{self.class.format_basis_points(sum)}%.")
        elsif milestones.last.amount_cents.negative?
          errors.add(:milestone_percentages, "can't split a total this small. Use fewer milestones.")
        end
      end
    end

    # Once issued, the terms are frozen (ADR-013). Only CHANGEABLE_AFTER_ISSUE
    # may change, and a save with no column changes, such as the PDF job
    # attaching the file, goes through.
    def issued_terms_unchanged
      return if draft_in_database?

      errors.add(:base, ISSUED) if (changed - CHANGEABLE_AFTER_ISSUE).any?
    end

    # What issuing needs beyond a valid draft (feature 22a, owner decision
    # 2026-12-14; feature 22d, 2026-12-16). Today is the app time zone's, Pacific/Auckland.
    def issuable
      if expires_on.nil?
        errors.add(:base, NEEDS_EXPIRY)
      elsif expires_on < Date.current
        errors.add(:base, EXPIRY_PASSED)
      end
      errors.add(:base, NEEDS_LINE) if kept_items.empty?
      # A revision replaces an original still open; one already accepted is agreed (feature 22d).
      errors.add(:base, format(ORIGINAL_ACCEPTED, revision_of.number)) if revision_of&.accepted?
    end

    def tax_rate_valid
      return if @tax_rate_percent.blank? || tax_rate_bps

      errors.add(:tax_rate_percent, "must be a percentage from 0 to 100, with at most 2 decimal places")
    end

    def party_present
      errors.add(:base, "A proposal needs a lead or a client.") unless lead || client_organization
    end

    def party_current
      if lead&.archived?
        errors.add(:base, RESTORE_LEAD)
      elsif client_organization&.archived?
        errors.add(:base, RESTORE_CLIENT)
      end
    end
end
