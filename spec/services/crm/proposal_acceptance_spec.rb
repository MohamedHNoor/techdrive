require "rails_helper"

# The recipient's accept or reject (OD-06 steps 4 to 6, feature 22c).
RSpec.describe Crm::ProposalAcceptance do
  include ActiveJob::TestHelper

  let(:proposal) { create(:proposal, :viewed, title: "Clinic booking system", expires_on: Date.new(2027, 1, 14)) }

  before { travel_to Time.zone.local(2026, 12, 15, 10) }

  # The form's values for `record`, carrying the digest of its issued terms.
  def form(record, **changes)
    { decision: "accepted", signer_name: "Aroha Ngata", signer_email: "Aroha@Example.test", terms_accepted: "1", reason: nil,
      snapshot_digest: record.snapshot_digest }.merge(changes)
  end

  def service(record = proposal, **changes) = described_class.new(Proposal.find(record.id), form(record, **changes))

  def expect_nothing_written
    expect(ProposalAcceptance.count).to eq(0)
    expect(AuditLog.where(action: %w[ proposal.accepted proposal.rejected ]).count).to eq(0)
    expect(EmailDelivery.count).to eq(0)
  end

  it "records an acceptance: one row from the request, the proposal accepted, one audit entry and one notice" do
    snapshot, digest = proposal.snapshot, proposal.snapshot_digest

    result = Current.set(ip_address: "203.0.113.7", user_agent: "Browser/1.0", request_id: "req-1") { service.call }

    expect(result).to eq(:accepted)
    acceptance = ProposalAcceptance.sole
    expect(acceptance).to have_attributes(proposal:, decision: "accepted", signer_name: "Aroha Ngata", signer_email: "aroha@example.test",
                                          reason: nil, snapshot_digest: digest, user_agent: "Browser/1.0", decided_at: Time.current)
    expect(acceptance.ip_address.to_s).to eq("203.0.113.7")
    expect(proposal.reload).to have_attributes(status: "accepted", accepted_at: Time.current, rejected_at: nil, snapshot:, snapshot_digest: digest)
    expect(AuditLog.where(action: "proposal.accepted").sole)
      .to have_attributes(actor: nil, actor_label: "recipient", auditable: proposal, client_organization: nil, user_agent: "Browser/1.0",
                          request_id: "req-1",
                          metadata: { "number" => proposal.number, "snapshot_digest" => digest, "proposal_acceptance_id" => acceptance.id,
                                      "signer_name" => "Aroha Ngata", "signer_email" => "aroha@example.test" })
    expect(EmailDelivery.sole).to have_attributes(mailer: "ProposalMailer", action: "accepted", record: acceptance, status: "queued")
  end

  it "records a rejection with its reason" do
    result = service(decision: "rejected", terms_accepted: "0", reason: "  The budget moved to next year. ").call

    expect(result).to eq(:rejected)
    expect(ProposalAcceptance.sole).to have_attributes(decision: "rejected", reason: "The budget moved to next year.")
    expect(proposal.reload).to have_attributes(status: "rejected", rejected_at: Time.current, accepted_at: nil)
    expect(AuditLog.where(action: "proposal.rejected").sole.metadata).not_to have_key("reason")
    expect(EmailDelivery.sole).to have_attributes(action: "rejected", record: ProposalAcceptance.sole)
  end

  it "decides a proposal that was sent but never viewed, and names an organisation's client on the audit entry" do
    sent = create(:proposal, :for_organization, :issued, expires_on: Date.new(2027, 1, 14))

    expect(service(sent).call).to eq(:accepted)
    expect(sent.reload).to have_attributes(status: "accepted", first_viewed_at: nil)
    expect(AuditLog.where(action: "proposal.accepted").sole.client_organization).to eq(sent.client_organization)
  end

  it "decides on the expiry date itself" do
    travel_to Time.zone.local(2027, 1, 14, 23, 59)

    expect(service.call).to eq(:accepted)
  end

  it "doesn't store a reason sent with an acceptance" do
    expect(service(reason: "Sneaked in").call).to eq(:accepted)
    expect(ProposalAcceptance.sole.reason).to be_nil
  end

  describe "a proposal that can't be decided" do
    it "is unavailable once past its expiry date" do
      travel_to Time.zone.local(2027, 1, 15, 0, 0)

      expect(service.call).to eq(:unavailable)
      expect_nothing_written
      expect(proposal.reload.status).to eq("viewed")
    end

    it "is unavailable as a draft" do
      draft = create(:proposal, expires_on: Date.new(2027, 1, 14))

      expect(described_class.new(draft, form(draft)).call).to eq(:unavailable)
      expect_nothing_written
    end

    it "is unavailable once decided, and the first decision stands" do
      expect(service.call).to eq(:accepted)

      expect(service(decision: "rejected", reason: "Changed my mind").call).to eq(:unavailable)
      expect(ProposalAcceptance.sole.decision).to eq("accepted")
      expect(proposal.reload.status).to eq("accepted")
      expect(EmailDelivery.count).to eq(1)
    end

    it "is unavailable when the form's digest isn't the issued terms'" do
      expect(service(snapshot_digest: "b" * 64).call).to eq(:unavailable)
      expect(service(snapshot_digest: nil).call).to eq(:unavailable)
      expect_nothing_written
    end

    it "is unavailable, and reported, when the stored terms no longer match their digest" do
      proposal.update_columns(snapshot: proposal.snapshot.merge("total_cents" => 1))
      allow(Rails.error).to receive(:report)

      expect(service.call).to eq(:unavailable)
      expect_nothing_written
      expect(Rails.error).to have_received(:report).with(an_instance_of(described_class::TermsChanged)).once
    end
  end

  describe "a form that isn't complete" do
    it "is invalid without a full name, with a bad email, or without the tick, and writes nothing" do
      { { signer_name: " " } => :signer_name, { signer_email: "not an email" } => :signer_email,
        { terms_accepted: "0" } => :terms_accepted, { terms_accepted: nil } => :terms_accepted,
        { decision: "maybe" } => :decision }.each do |changes, attribute|
        decision = service(**changes)

        expect(decision.call).to eq(:invalid)
        expect(decision.acceptance.errors[attribute]).to be_present
      end

      expect_nothing_written
      expect(proposal.reload.status).to eq("viewed")
    end
  end

  it "keeps the decision when the notice can't be queued, and reports why" do
    allow_any_instance_of(EmailDeliveryJob).to receive(:enqueue)
      .and_raise(SolidQueue::Job::EnqueueError, "ActiveRecord::ConnectionNotEstablished: the queue database is down")
    allow(Rails.error).to receive(:report).and_call_original

    expect(service.call).to eq(:accepted)

    expect(proposal.reload.status).to eq("accepted")
    expect(EmailDelivery.sole).to have_attributes(status: "failed", error_class: "SolidQueue::Job::EnqueueError")
    expect(Rails.error).to have_received(:report).with(instance_of(SolidQueue::Job::EnqueueError)).once
  end

  describe "two decisions on the same proposal at once", concurrency: %w[ proposal_acceptances email_deliveries ] do
    # Thread A accepts and keeps its transaction open. Thread B's rejection must
    # wait on the proposal's row lock, then find it accepted. Without the lock
    # both would pass the status check, and the unique index would refuse one
    # with an error.
    #
    # These rows are really committed, so the ones this example made are
    # deleted by id, children first, pass or fail.
    after do
      next unless @proposal

      ProposalAcceptance.where(proposal_id: @proposal.id).delete_all
      EmailDelivery.delete_all
      AuditLog.where(auditable_type: "Proposal", auditable_id: @proposal.id).delete_all
      ProposalItem.where(proposal_id: @proposal.id).delete_all
      Proposal.where(id: @proposal.id).delete_all
      Lead.where(id: @proposal.lead_id).delete_all
      StaffMembership.where(user_id: @admin.id).delete_all
      User.where(id: @admin.id).delete_all
    end

    # Only records made here: the outer `proposal` would be committed and left behind.
    it "records the first and refuses the second" do
      admin = @admin = create(:user, :admin)
      contested = @proposal = create(:proposal, :viewed, created_by: admin, expires_on: Date.new(2027, 1, 14))
      a_decided = Queue.new
      a_release = Queue.new
      results = Queue.new

      thread_a = Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          Proposal.transaction do
            results << described_class.new(Proposal.find(contested.id), form(contested)).call
            a_decided << true
            a_release.pop
          end
        end
      end.tap { it.report_on_exception = false }
      a_decided.pop(timeout: 10) or (thread_a.join(1); raise "thread A did not decide within 10 seconds")

      b_done = Queue.new
      thread_b = Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          results << described_class.new(Proposal.find(contested.id), form(contested, decision: "rejected", reason: "No")).call
          b_done << true
        end
      end.tap { it.report_on_exception = false }

      sleep 0.3 # long enough for B's lock request to reach the database
      b_finished_first = !b_done.empty?
      a_release << true
      [ thread_a, thread_b ].each { it.join(10) or raise "a thread did not finish" }

      expect(b_finished_first).to be(false)
      expect([ results.pop, results.pop ]).to eq(%i[ accepted unavailable ])
      expect(ProposalAcceptance.where(proposal_id: contested.id).pluck(:decision)).to eq([ "accepted" ])
      expect(contested.reload.status).to eq("accepted")
      expect(AuditLog.where(auditable_id: contested.id, action: %w[ proposal.accepted proposal.rejected ]).count).to eq(1)
    end
  end
end
