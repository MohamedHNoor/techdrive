# A milestone in a proposal's payment schedule (docs/database-schema.md §4,
# feature 21c, ADR-031). The schedule is split one way: by percentage, when
# the form's percentage such as "30" becomes basis points and Proposal works
# out the amount from its total, or by fixed amount, when the form's amount
# such as "1,250.00" becomes the cents and the percentage is NULL. Which
# inputs are checked follows the proposal's split.
class ProposalMilestone < ApplicationRecord
  TITLE_LENGTH = 150
  DESCRIPTION_LENGTH = 2_000

  # Touching keeps the proposal's "Updated" time right when only a milestone changes.
  belongs_to :proposal, inverse_of: :proposal_milestones, touch: true

  # An issued proposal's lines and schedule are frozen with it (ADR-013), so
  # adding, saving or deleting one raises ActiveRecord::ReadOnlyRecord.
  def readonly? = super || (proposal.present? && !proposal.draft_in_database?)

  # NUL characters are removed because Postgres refuses them in text.
  normalizes :title, with: ->(value) { value.delete("\0").strip }
  normalizes :description, with: ->(value) { value.delete("\0").strip.presence }

  validates :title, presence: true, length: { maximum: TITLE_LENGTH }
  validates :description, length: { maximum: DESCRIPTION_LENGTH }
  # Years 1 to 9999 only, as the form's min and max also say (the lesson of F-42).
  validates :due_on, comparison: { greater_than_or_equal_to: Date.new(1), less_than_or_equal_to: Date.new(9999, 12, 31),
                                   message: "must be a real date" }, allow_nil: true
  validate :percentage_valid, if: :split_by_percentage?
  validate :amount_valid, unless: :split_by_percentage?

  # The percentage as the form shows it: the text typed, or the saved basis points as "30" or "33.33".
  def percentage
    return @percentage if defined?(@percentage)

    Proposal.format_basis_points(percentage_bps) if percentage_bps
  end

  def percentage=(value)
    @percentage = value.to_s.strip
    self.percentage_bps = (Proposal.parse_basis_points(@percentage) unless @percentage.empty?)
  end

  # The amount as the form shows it: the text typed, or the saved cents as "1250.00".
  def amount
    return @amount if defined?(@amount)

    format("%d.%02d", *amount_cents.divmod(100)) if amount_cents
  end

  def amount=(value)
    @amount = value.to_s
    @entered_amount_cents = ProposalItem.parse_cents(@amount)
  end

  # The typed amount in cents, or the saved one when nothing was typed; nil when it isn't an amount.
  def entered_amount_cents = defined?(@amount) ? @entered_amount_cents : amount_cents

  # A percentage from 0.01 to 100.
  def percentage_given? = percentage_bps&.between?(1, 10_000) || false

  # A fixed amount above zero and within the storage ceiling.
  def amount_given? = entered_amount_cents.present? && entered_amount_cents.between?(1, Proposal::MAX_AMOUNT_CENTS)

  private
    def split_by_percentage? = proposal.nil? || proposal.milestone_split != "amount"

    def percentage_valid
      return if percentage_given?

      if percentage.blank?
        errors.add(:percentage, :blank)
      else
        errors.add(:percentage, "must be a percentage from 0.01 to 100, with at most 2 decimal places")
      end
    end

    def amount_valid
      cents = entered_amount_cents
      if cents.nil?
        errors.add(:amount, amount.blank? ? :blank : ProposalItem::AMOUNT_MESSAGE)
      elsif cents.zero?
        errors.add(:amount, "must be greater than 0")
      elsif cents > Proposal::MAX_AMOUNT_CENTS
        errors.add(:amount, "is too large")
      end
    end
end
