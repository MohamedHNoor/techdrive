require "rails_helper"

RSpec.describe ProposalItem do
  def errors_on(attribute, **attributes)
    item = build(:proposal_item, **attributes)
    item.valid?
    item.errors[attribute]
  end

  describe ".parse_cents" do
    it "turns digits, optional thousands commas and up to two decimals into exact cents" do
      expect(described_class.parse_cents("1250")).to eq(125_000)
      expect(described_class.parse_cents("1,250.5")).to eq(125_050)
      expect(described_class.parse_cents("1250.05")).to eq(125_005)
      expect(described_class.parse_cents("0.5")).to eq(50)
      expect(described_class.parse_cents("007")).to eq(700)
      expect(described_class.parse_cents(" 12 ")).to eq(1_200)
      expect(described_class.parse_cents("1,234,567.89")).to eq(123_456_789)
    end

    it "refuses anything else" do
      [ "", " ", "abc", "12.345", "-5", "1,25", "12,34.00", "1.2.3", "$10", "NZD 10", "1e3", "10.", ".5", "１２" ].each do |text|
        expect(described_class.parse_cents(text)).to be_nil, "expected #{text.inspect} to be refused"
      end
    end
  end

  describe "#unit_amount" do
    it "shows the text typed, or the saved cents with two decimals" do
      expect(build(:proposal_item, unit_amount: "1,250.5").unit_amount).to eq("1,250.5")
      expect(build(:proposal_item, unit_amount: "1,250.5").unit_amount_cents).to eq(125_050)

      saved = described_class.new(unit_amount_cents: 125_005)
      expect(saved.unit_amount).to eq("1250.05")
      expect(described_class.new(unit_amount_cents: 7).unit_amount).to eq("0.07")
      expect(described_class.new.unit_amount).to be_nil
    end

    it "keeps text it can't read, with no cents" do
      item = build(:proposal_item, unit_amount: "12.345")

      expect(item.unit_amount).to eq("12.345")
      expect(item.unit_amount_cents).to be_nil
    end
  end

  describe "validation" do
    it "accepts a complete line" do
      expect(build(:proposal_item)).to be_valid
    end

    it "needs a description of at most 500 characters, stripped and without NUL characters" do
      expect(errors_on(:description, description: " ")).to include("can't be blank")
      expect(errors_on(:description, description: "a" * 501)).to include("is too long (maximum is 500 characters)")
      expect(build(:proposal_item, description: "  Design\0 sprint  ").tap(&:valid?).description).to eq("Design sprint")
    end

    it "needs a quantity above 0 with at most two decimals, refusing rather than rounding" do
      expect(errors_on(:quantity, quantity: "")).to include("can't be blank")
      expect(errors_on(:quantity, quantity: "1.005")).to eq([ "can have at most 2 decimal places" ])
      expect(errors_on(:quantity, quantity: "abc")).to eq([ "must be a number like 1 or 2.5" ])
      expect(errors_on(:quantity, quantity: "-1")).to eq([ "must be a number like 1 or 2.5" ])
      expect(errors_on(:quantity, quantity: "0")).to eq([ "must be greater than 0" ])
      expect(errors_on(:quantity, quantity: "0.00")).to eq([ "must be greater than 0" ])
      expect(errors_on(:quantity, quantity: "100000000")).to eq([ "must be at most 99,999,999.99" ])
      expect(errors_on(:quantity, quantity: " 2.5 ")).to be_empty
      expect(errors_on(:quantity, quantity: "99999999.99")).to be_empty
    end

    it "needs a unit amount it can read, up to the storage ceiling" do
      expect(errors_on(:unit_amount, unit_amount: "")).to eq([ "can't be blank" ])
      expect(errors_on(:unit_amount, unit_amount: "ten")).to eq([ "must be an amount like 1250.00" ])
      expect(errors_on(:unit_amount, unit_amount: "1000000000000.00")).to be_empty
      expect(errors_on(:unit_amount, unit_amount: "1000000000000.01")).to eq([ "is too large" ])
      expect(errors_on(:unit_amount, unit_amount: "0")).to be_empty
    end

    it "refuses a line whose amount passes the storage ceiling" do
      expect(errors_on(:amount_cents, quantity: "99999999.99", unit_amount: "100000.00")).to eq([ "is too large" ])
    end
  end

  describe "#calculate_amount" do
    def amount(quantity, unit_amount_cents)
      described_class.new(quantity: quantity, unit_amount_cents: unit_amount_cents).calculate_amount
    end

    it "is quantity times unit amount, rounded half up to whole cents" do
      expect(amount("1.5", 33_333)).to eq(50_000)   # 49,999.5
      expect(amount("2.25", 10_001)).to eq(22_502)  # 22,502.25
      expect(amount("0.5", 1)).to eq(1)             # 0.5
      expect(amount("3", 10_003)).to eq(30_009)
    end

    it "is nil until the quantity and unit amount are both valid" do
      expect(amount("", 100)).to be_nil
      expect(amount("1.005", 100)).to be_nil
      expect(amount("0", 100)).to be_nil
      expect(amount("2", nil)).to be_nil
    end
  end
end
