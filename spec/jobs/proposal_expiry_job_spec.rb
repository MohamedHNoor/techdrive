require "rails_helper"

RSpec.describe ProposalExpiryJob, type: :job do
  # The scheduled run: 00:15 in Pacific/Auckland, the app time zone.
  let(:now) { Time.zone.local(2026, 12, 16, 0, 15) }
  let(:today) { now.to_date }

  def expiries = AuditLog.where(action: "proposal.expired")

  before { travel_to now }

  it "expires a sent or viewed proposal whose expiry date has passed, once" do
    sent = create(:proposal, :issued, expires_on: today - 1)
    viewed = create(:proposal, :viewed, expires_on: today - 30)

    described_class.perform_now(now:)

    [ sent, viewed ].each do |proposal|
      expect(proposal.reload).to have_attributes(status: "expired", expired_at: now)
      expect(expiries.where(auditable: proposal).sole).to have_attributes(
        actor: nil, actor_label: "system", client_organization: nil,
        metadata: { "number" => proposal.number, "reason" => "expiry_date" }
      )
    end

    travel 1.day
    expect { described_class.perform_now }.not_to change { [ expiries.count, sent.reload.updated_at, viewed.reload.updated_at ] }
  end

  it "keeps a proposal open through its whole expiry date" do
    proposal = create(:proposal, :viewed, expires_on: today)

    described_class.perform_now(now:)

    expect(proposal.reload).to have_attributes(status: "viewed", expired_at: nil)
    expect(expiries).to be_empty
  end

  it "leaves drafts and decided or already expired proposals alone" do
    draft = create(:proposal, expires_on: today - 1)
    decided = %i[ accepted rejected expired ].map { create(:proposal, it, expires_on: today - 1) }

    expect { described_class.perform_now(now:) }
      .not_to change { [ draft, *decided ].map { it.reload.attributes } }
    expect(expiries).to be_empty
  end

  it "records the organisation of a client's proposal" do
    proposal = create(:proposal, :for_organization, :issued, expires_on: today - 1)

    described_class.perform_now(now:)

    expect(expiries.sole.client_organization).to eq(proposal.client_organization)
  end

  it "leaves a proposal decided after the run read the ids, by checking again under the row lock" do
    proposal = create(:proposal, :viewed, expires_on: today - 1)
    job = described_class.new
    allow(job).to receive(:expire).and_wrap_original do |original, id, *rest|
      Proposal.where(id:).update_all(status: "accepted", accepted_at: now)
      original.call(id, *rest)
    end

    job.perform(now:)

    expect(proposal.reload).to have_attributes(status: "accepted", expired_at: nil)
    expect(expiries).to be_empty
  end

  it "kills the review link" do
    proposal = create(:proposal, :viewed, expires_on: today - 1)
    token = proposal.generate_token_for(:review)

    described_class.perform_now(now:)

    expect(Proposal.find_by_token_for(:review, token)).to be_nil
  end
end
