require "rails_helper"

# The recipient's decision row (OD-06 steps 4 and 5, feature 22c).
RSpec.describe ProposalAcceptance do
  let(:proposal) { create(:proposal, :viewed) }

  def decision(**attributes) = build(:proposal_acceptance, proposal:, **attributes)
  def errors_on(record, attribute) = record.tap(&:validate).errors.full_messages_for(attribute)

  describe "validation" do
    it "accepts a complete acceptance and a complete rejection" do
      expect(decision).to be_valid
      expect(decision(decision: "rejected", terms_accepted: nil, reason: "Too expensive")).to be_valid
      expect(decision(decision: "rejected", terms_accepted: nil, reason: nil)).to be_valid
    end

    it "needs a full name and email address of a sensible length" do
      expect(errors_on(decision(signer_name: " "), :signer_name)).to include("Full name can't be blank")
      expect(errors_on(decision(signer_email: ""), :signer_email)).to include("Email address can't be blank")
      expect(errors_on(decision(signer_name: "a" * 101), :signer_name)).to include("Full name is too long (maximum is 100 characters)")
      expect(errors_on(decision(signer_email: "#{"a" * 250}@example.test"), :signer_email))
        .to include("Email address is too long (maximum is 255 characters)")
      expect(decision(signer_name: "a" * 100)).to be_valid
    end

    it "checks the email address" do
      expect(errors_on(decision(signer_email: "not an email"), :signer_email)).to eq([ "Email address is invalid" ])
    end

    it "needs the terms box ticked to accept, sent as false or left out" do
      expect(errors_on(decision(terms_accepted: "0"), :terms_accepted)).to eq([ "The terms box must be ticked to accept the proposal" ])
      expect(errors_on(decision(terms_accepted: nil), :terms_accepted)).to eq([ "The terms box must be ticked to accept the proposal" ])
      expect(decision(terms_accepted: "1")).to be_valid
    end

    it "doesn't need the terms box to reject" do
      expect(decision(decision: "rejected", terms_accepted: "0")).to be_valid
    end

    it "keeps a reason to rejections, at a sensible length" do
      expect(errors_on(decision(reason: "Changed my mind"), :reason)).to eq([ "Reason must be blank" ])
      expect(errors_on(decision(decision: "rejected", reason: "a" * 10_001), :reason))
        .to eq([ "Reason is too long (maximum is 10000 characters)" ])
    end

    it "takes only accepted or rejected" do
      expect(errors_on(decision(decision: "maybe"), :decision)).to eq([ "Decision is not included in the list" ])
    end

    it "needs the digest and the decision time" do
      expect(errors_on(decision(snapshot_digest: nil), :snapshot_digest)).to eq([ "Snapshot digest can't be blank" ])
      expect(errors_on(decision(decided_at: nil), :decided_at)).to eq([ "Decided at can't be blank" ])
    end
  end

  it "trims the name, lowercases the email, empties a blank reason and drops NUL characters" do
    accepted = decision(signer_name: "  Aroha\0 Ngata ", signer_email: " Aroha@Example.TEST\0 ")
    rejected = decision(decision: "rejected", reason: " \0 ")

    expect(accepted).to have_attributes(signer_name: "Aroha Ngata", signer_email: "aroha@example.test")
    expect(rejected.reason).to be_nil
  end

  it "can't be changed or deleted once saved" do
    saved = create(:proposal_acceptance, proposal:)

    expect { saved.update!(signer_name: "Someone else") }.to raise_error(ActiveRecord::ReadOnlyRecord)
    expect { saved.destroy! }.to raise_error(ActiveRecord::ReadOnlyRecord)
    expect(ProposalAcceptance.find(saved.id).signer_name).to eq(proposal.recipient_name)
  end

  describe "database checks" do
    let!(:saved) { create(:proposal_acceptance, proposal:) }

    def refused(error = ActiveRecord::CheckViolation, &block)
      expect { ProposalAcceptance.transaction(requires_new: true, &block) }.to raise_error(error)
    end

    # The row is read-only to the model, so these go straight to the table.
    it "refuses a decision other than accepted or rejected, and a reason on an acceptance" do
      row = ProposalAcceptance.where(id: saved.id)

      refused { row.update_all(decision: "maybe") }
      refused { row.update_all(reason: "A reason") }
      expect { row.update_all(decision: "rejected", reason: "A reason") }.not_to raise_error
    end

    it "refuses a second decision on the same proposal" do
      refused(ActiveRecord::RecordNotUnique) { create(:proposal_acceptance, :rejected, proposal:) }
    end
  end
end
