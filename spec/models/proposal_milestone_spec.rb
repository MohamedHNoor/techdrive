require "rails_helper"

RSpec.describe ProposalMilestone do
  # A milestone on an unsaved proposal split the given way, validated.
  def milestone(split: "percentage", **attributes)
    proposal = build(:proposal, milestone_split: split)
    proposal.proposal_milestones.build(title: "Deposit", **attributes).tap(&:valid?)
  end

  describe "validation" do
    it "accepts a titled milestone with a percentage, or with an amount when split by amount" do
      expect(milestone(percentage: "30").errors).to be_empty
      expect(milestone(split: "amount", amount: "1,250.00").errors).to be_empty
      expect(build(:proposal_milestone)).to be_valid
    end

    it "needs a title of at most 150 characters, stripped and without NUL characters" do
      expect(milestone(title: " ", percentage: "30").errors[:title]).to eq([ "can't be blank" ])
      expect(milestone(title: "a" * 151, percentage: "30").errors[:title]).to eq([ "is too long (maximum is 150 characters)" ])
      expect(milestone(title: " Dep\0osit ", percentage: "30").title).to eq("Deposit")
    end

    it "keeps a description of at most 2,000 characters, storing a blank one as nothing" do
      expect(milestone(percentage: "30", description: "a" * 2_001).errors[:description])
        .to eq([ "is too long (maximum is 2000 characters)" ])
      expect(milestone(percentage: "30", description: " \0 ").description).to be_nil
      expect(milestone(percentage: "30", description: " Kick-off\nand design ").description).to eq("Kick-off\nand design")
    end

    it "accepts due dates from year 1 to 9999 only" do
      expect(milestone(percentage: "30", due_on: "2027-03-01").errors).to be_empty
      expect(milestone(percentage: "30", due_on: Date.new(10_000, 1, 1)).errors[:due_on]).to eq([ "must be a real date" ])
      expect(milestone(percentage: "30", due_on: nil).errors).to be_empty
    end
  end

  describe "split by percentage" do
    it "reads a percentage from 0.01 to 100 with up to two decimals as exact basis points" do
      expect(%w[ 0.01 30 33.33 12.5 100 ].map { milestone(percentage: it).percentage_bps }).to eq([ 1, 3_000, 3_333, 1_250, 10_000 ])
    end

    it "refuses a blank, zero or malformed percentage, keeping the text typed" do
      expect(milestone(percentage: "").errors[:percentage]).to eq([ "can't be blank" ])
      message = "must be a percentage from 0.01 to 100, with at most 2 decimal places"
      %w[ 0 0.00 100.01 12.345 -5 abc 1,000 ].each do |text|
        refused = milestone(percentage: text)
        expect(refused.errors[:percentage]).to eq([ message ]), text
        expect(refused.percentage).to eq(text)
      end
    end

    it "ignores the amount typed" do
      expect(milestone(percentage: "30", amount: "not an amount").errors).to be_empty
    end

    it "shows a saved percentage without trailing zeros" do
      expect([ 3_000, 3_333, 1_250, 1 ].map { described_class.new(percentage_bps: it).percentage }).to eq(%w[ 30 33.33 12.5 0.01 ])
      expect(described_class.new.percentage).to be_nil
    end
  end

  describe "split by amount" do
    it "reads an amount like 1,250.50 as exact cents" do
      expect(milestone(split: "amount", amount: "1,250.5").entered_amount_cents).to eq(125_050)
      expect(milestone(split: "amount", amount: "100").entered_amount_cents).to eq(10_000)
    end

    it "refuses a blank, malformed, zero or oversized amount" do
      expect(milestone(split: "amount", amount: "").errors[:amount]).to eq([ "can't be blank" ])
      expect(milestone(split: "amount", amount: "12.345").errors[:amount]).to eq([ "must be an amount like 1250.00" ])
      expect(milestone(split: "amount", amount: "-5").errors[:amount]).to eq([ "must be an amount like 1250.00" ])
      expect(milestone(split: "amount", amount: "0.00").errors[:amount]).to eq([ "must be greater than 0" ])
      expect(milestone(split: "amount", amount: "1000000000000.01").errors[:amount]).to eq([ "is too large" ])
    end

    it "ignores the percentage typed" do
      expect(milestone(split: "amount", amount: "10", percentage: "abc").errors).to be_empty
    end

    it "shows a saved amount as 1250.00" do
      expect(described_class.new(amount_cents: 125_000).amount).to eq("1250.00")
      expect(described_class.new.amount).to be_nil
    end
  end
end
