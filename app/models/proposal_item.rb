# A priced line on a proposal (docs/database-schema.md §4, feature 21b). The
# form gives the unit amount as text such as "1,250.50", which becomes integer
# cents with exact maths, never a Float. The amount is quantity times unit
# amount, rounded half up; Proposal works it out before every save, from the
# lines it keeps, and adds the lines up.
class ProposalItem < ApplicationRecord
  DESCRIPTION_LENGTH = 500
  MAX_QUANTITY = BigDecimal("99999999.99")
  QUANTITY_FORMAT = /\A\d+(\.\d{1,2})?\z/
  # Digits, optionally grouped in threes with commas, and at most two decimals.
  AMOUNT_FORMAT = /\A(\d{1,3}(,\d{3})+|\d+)(\.\d{1,2})?\z/
  AMOUNT_MESSAGE = "must be an amount like 1250.00".freeze

  # Touching keeps the proposal's "Updated" time right when only a line changes.
  belongs_to :proposal, inverse_of: :proposal_items, touch: true

  # An issued proposal's lines and schedule are frozen with it (ADR-013), so
  # adding, saving or deleting one raises ActiveRecord::ReadOnlyRecord.
  def readonly? = super || (proposal.present? && !proposal.draft_in_database?)

  # NUL characters are removed because Postgres refuses them in text.
  normalizes :description, with: ->(value) { value.delete("\0").strip }

  validates :description, presence: true, length: { maximum: DESCRIPTION_LENGTH }
  validate :quantity_valid
  validate :unit_amount_valid
  validates :amount_cents, numericality: { less_than_or_equal_to: ->(_) { Proposal::MAX_AMOUNT_CENTS }, message: "is too large" },
                           allow_nil: true

  before_validation :calculate_amount

  # Exact cents for text such as "1,250.5", or nil when it isn't an amount.
  def self.parse_cents(text)
    text = text.to_s.strip
    return unless text.match?(AMOUNT_FORMAT)

    units, fraction = text.delete(",").split(".")
    Integer(units, 10) * 100 + Integer(fraction.to_s.ljust(2, "0"), 10)
  end

  # The unit amount as the form shows it: the text typed, or the saved cents as "1250.00".
  def unit_amount
    return @unit_amount if defined?(@unit_amount)

    format("%d.%02d", *unit_amount_cents.divmod(100)) if unit_amount_cents
  end

  def unit_amount=(value)
    @unit_amount = value.to_s
    self.unit_amount_cents = self.class.parse_cents(@unit_amount)
  end

  # Quantity times unit amount, rounded half up, or nil until both are valid.
  def calculate_amount
    self.amount_cents = (Rounding.half_up(quantity * unit_amount_cents) if quantity_text_valid? && quantity&.positive? && unit_amount_cents)
  end

  private
    # The text as given, so "1.005" is refused rather than rounded by the decimal column.
    def quantity_text = quantity_before_type_cast.is_a?(String) ? quantity_before_type_cast.strip : quantity_before_type_cast

    def quantity_text_valid? = !quantity_text.is_a?(String) || quantity_text.match?(QUANTITY_FORMAT)

    def quantity_valid
      text = quantity_text
      if text.blank?
        errors.add(:quantity, :blank)
      elsif text.is_a?(String) && text.match?(/\A\d+\.\d{3,}\z/)
        errors.add(:quantity, "can have at most 2 decimal places")
      elsif !quantity_text_valid?
        errors.add(:quantity, "must be a number like 1 or 2.5")
      elsif !quantity.positive?
        errors.add(:quantity, "must be greater than 0")
      elsif quantity > MAX_QUANTITY
        errors.add(:quantity, "must be at most 99,999,999.99")
      end
    end

    def unit_amount_valid
      if unit_amount_cents.nil?
        errors.add(:unit_amount, @unit_amount.blank? ? :blank : AMOUNT_MESSAGE)
      elsif unit_amount_cents > Proposal::MAX_AMOUNT_CENTS
        errors.add(:unit_amount, "is too large")
      end
    end
end
