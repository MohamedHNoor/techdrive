require "rails_helper"

RSpec.describe Crm::ProposalIssuance do
  include ActiveJob::TestHelper

  def issue(proposal, actor: world.admin) = described_class.new(Proposal.find(proposal.id), actor:).call

  def issuable(**attributes) = create(:proposal, expires_on: Date.current + 30, items: [ { description: "Design" } ], **attributes)

  let(:year) { Time.current.year }

  it "numbers a lead's proposal, freezes its snapshot and records the issue" do
    lead = create(:lead, stage: "qualified")
    proposal = issuable(lead:, title: "Clinic booking system")

    freeze_time do
      expect { expect(issue(proposal)).to eq(:issued) }.to have_enqueued_job(GenerateDocumentPdfJob).with(proposal)

      proposal.reload
      expect(proposal).to have_attributes(status: "sent", number: "PRO-#{year}-0001", issued_at: Time.current)
      expect(proposal.snapshot).to eq(JSON.parse(ProposalSnapshot.build(proposal).to_json))
      expect(proposal.snapshot["number"]).to eq("PRO-#{year}-0001")
      expect(proposal.snapshot_digest).to eq(ProposalSnapshot.digest(proposal.snapshot))
      expect(AuditLog.where(action: "proposal.issued").sole).to have_attributes(
        actor: world.admin, auditable: proposal, client_organization: nil, visibility: "internal",
        metadata: { "number" => "PRO-#{year}-0001", "snapshot_digest" => proposal.snapshot_digest })
      issued_entry = lead.lead_activities.find_by!(kind: "proposal")
      expect(issued_entry).to have_attributes(actor: world.admin, occurred_at: Time.current, body: "Clinic booking system",
                                              metadata: { "event" => "issued", "proposal_id" => proposal.id, "number" => "PRO-#{year}-0001" })
    end
  end

  it "lists the stage change above the issue on the lead's timeline" do
    lead = create(:lead, stage: "new")

    issue(issuable(lead:))

    expect(lead.lead_activities.newest_first.map(&:kind)).to eq(%w[ stage_change proposal ])
  end

  %w[ new contacted qualified ].each do |stage|
    it "moves a lead at #{stage.humanize} to Proposal sent, on its timeline" do
      lead = create(:lead, stage:)

      issue(issuable(lead:))

      expect(lead.reload.stage).to eq("proposal_sent")
      expect(lead.lead_activities.find_by!(kind: "stage_change")).to have_attributes(
        actor: world.admin, metadata: { "from" => stage, "to" => "proposal_sent" })
    end
  end

  [ [ "negotiation", {} ], [ "won", {} ], [ "lost", { lost_reason: "Went with another agency" } ], [ "proposal_sent", {} ] ].each do |stage, extra|
    it "leaves a lead at #{stage.humanize} where it is" do
      lead = create(:lead, stage:, **extra)

      expect(issue(issuable(lead:))).to eq(:issued)

      expect(lead.reload.stage).to eq(stage)
      expect(lead.lead_activities.pluck(:kind)).to eq(%w[ proposal ])
    end
  end

  it "issues an organisation's proposal without touching any lead" do
    organization = create(:client_organization)
    proposal = issuable(lead: nil, client_organization: organization)

    expect(issue(proposal, actor: world.staff_leads)).to eq(:issued)

    expect(proposal.reload).to be_sent
    expect(AuditLog.where(action: "proposal.issued").sole).to have_attributes(actor: world.staff_leads, client_organization: organization)
    expect(LeadActivity.count).to eq(0)
  end

  it "numbers proposals in order" do
    first = issuable
    second = issuable

    issue(first)
    issue(second)

    expect([ first.reload.number, second.reload.number ]).to eq([ "PRO-#{year}-0001", "PRO-#{year}-0002" ])
  end

  it "changes nothing for a proposal that is already issued" do
    proposal = issuable
    issue(proposal)
    issued = proposal.reload.attributes

    expect { expect(issue(proposal)).to eq(:already_issued) }.not_to have_enqueued_job(GenerateDocumentPdfJob)

    expect(proposal.reload.attributes).to eq(issued)
    expect(AuditLog.where(action: "proposal.issued").count).to eq(1)
    expect(DocumentSequence.sole.last_value).to eq(1)
  end

  it "refuses a draft that can't be issued, using no number and writing nothing" do
    lead = create(:lead, stage: "new")
    proposal = create(:proposal, lead:, expires_on: nil)
    service = described_class.new(Proposal.find(proposal.id), actor: world.admin)

    expect { expect(service.call).to eq(:invalid) }.not_to have_enqueued_job(GenerateDocumentPdfJob)

    expect(service.send(:proposal).errors[:base]).to eq([ Proposal::NEEDS_EXPIRY, Proposal::NEEDS_LINE ])
    expect(proposal.reload).to have_attributes(status: "draft", number: nil, snapshot: nil)
    expect(DocumentSequence.count).to eq(0)
    expect(AuditLog.where(action: "proposal.issued")).to be_empty
    expect(lead.reload.stage).to eq("new")
    expect(lead.lead_activities).to be_empty
  end

  it "refuses a proposal whose lead is archived" do
    proposal = issuable
    proposal.lead.archive!(by: world.admin)

    expect(issue(proposal)).to eq(:invalid)
    expect(proposal.reload).to be_draft
  end

  # Another member of staff archives the party between the issue's read of the
  # proposal and its lock on the party (F-54).
  def archive_just_before_lock(model)
    allow_any_instance_of(model).to receive(:lock!).and_wrap_original do |original, *args|
      model.where(id: original.receiver.id).update_all(model == Lead ? { archived_at: Time.current } : { status: "archived", archived_at: Time.current })
      original.call(*args)
    end
  end

  def expect_nothing_issued(service, proposal, message)
    expect(service.send(:proposal).errors[:base]).to eq([ message ])
    expect(proposal.reload).to have_attributes(status: "draft", number: nil, snapshot: nil)
    expect(DocumentSequence.count).to eq(0)
    expect(AuditLog.where(action: "proposal.issued")).to be_empty
  end

  %w[ new negotiation ].each do |stage|
    it "refuses a draft whose lead at #{stage.humanize} is archived just before the issue locks it (F-54)" do
      lead = create(:lead, stage:)
      proposal = issuable(lead:)
      service = described_class.new(Proposal.find(proposal.id), actor: world.admin)
      archive_just_before_lock(Lead)

      expect { expect(service.call).to eq(:invalid) }.not_to have_enqueued_job(GenerateDocumentPdfJob)

      expect_nothing_issued(service, proposal, Proposal::RESTORE_LEAD)
      expect(lead.reload).to have_attributes(stage:, archived?: true)
      expect(lead.lead_activities).to be_empty
    end
  end

  it "refuses an organisation's draft whose client is archived just before the issue locks it (F-54)" do
    proposal = issuable(lead: nil, client_organization: create(:client_organization))
    service = described_class.new(Proposal.find(proposal.id), actor: world.admin)
    archive_just_before_lock(ClientOrganization)

    expect { expect(service.call).to eq(:invalid) }.not_to have_enqueued_job(GenerateDocumentPdfJob)

    expect_nothing_issued(service, proposal, Proposal::RESTORE_CLIENT)
  end

  it "keeps the issue when the PDF job cannot be enqueued, and reports why" do
    proposal = issuable
    allow(GenerateDocumentPdfJob).to receive(:perform_later).and_return(false)
    allow(Rails.error).to receive(:report)

    expect(issue(proposal)).to eq(:issued)

    expect(proposal.reload).to be_sent
    expect(Rails.error).to have_received(:report).with(an_instance_of(ActiveJob::EnqueueError))
  end

  describe "a revision" do
    def revision_of(original) = issuable(lead: original.lead, revision_of: original)
    def expiries = AuditLog.where(action: "proposal.expired")

    it "closes an original still open, so only the revision's link works" do
      %i[ issued viewed ].each do |state|
        original = create(:proposal, state)
        token = original.generate_token_for(:review)
        revision = revision_of(original)
        service = described_class.new(Proposal.find(revision.id), actor: world.staff_leads)

        expect(service.call).to eq(:issued)

        revision.reload
        expect(original.reload).to have_attributes(status: "expired", expired_at: revision.issued_at)
        expect(service.closed_original).to eq(original)
        expect(expiries.where(auditable: original).sole).to have_attributes(
          actor: world.staff_leads, client_organization: nil,
          metadata: { "number" => original.number, "reason" => "revised", "revision_id" => revision.id, "revision_number" => revision.number })
        expect(Proposal.find_by_token_for(:review, token)).to be_nil
        expect(revision.reload.generate_token_for(:review)).to be_present
      end
    end

    it "makes a later decision on the closed original unavailable" do
      original = create(:proposal, :viewed)
      issue(revision_of(original))

      decision = Crm::ProposalAcceptance.new(Proposal.find(original.id),
                                             { decision: "accepted", signer_name: "Aroha Ngata", signer_email: "aroha@example.test",
                                               terms_accepted: "1", snapshot_digest: original.snapshot_digest })

      expect(decision.call).to eq(:unavailable)
      expect(original.reload).to be_expired
      expect(ProposalAcceptance.where(proposal: original)).to be_empty
    end

    it "leaves a rejected or expired original as it was" do
      %i[ rejected expired ].each do |state|
        original = create(:proposal, state)
        before = original.reload.attributes
        service = described_class.new(Proposal.find(revision_of(original).id), actor: world.admin)

        expect(service.call).to eq(:issued)

        expect(original.reload.attributes).to eq(before)
        expect(service.closed_original).to be_nil
      end
      expect(expiries).to be_empty
    end

    it "refuses a revision whose original was accepted, using no number and writing nothing" do
      original = create(:proposal, :viewed)
      revision = revision_of(original)
      create(:proposal_acceptance, proposal: original)
      original.update!(status: "accepted", accepted_at: Time.current)
      service = described_class.new(Proposal.find(revision.id), actor: world.admin)

      expect { expect(service.call).to eq(:invalid) }.not_to have_enqueued_job(GenerateDocumentPdfJob)

      expect(revision.reload).to have_attributes(status: "draft", number: nil)
      expect(original.reload).to be_accepted
      expect(DocumentSequence.count).to eq(0)
      expect(AuditLog.where(action: %w[ proposal.issued proposal.expired ])).to be_empty
    end

    it "closes nothing when an ordinary draft is issued" do
      service = described_class.new(Proposal.find(issuable.id), actor: world.admin)

      expect(service.call).to eq(:issued)
      expect(service.closed_original).to be_nil
      expect(expiries).to be_empty
    end
  end

  describe "two issues of the same draft at once", concurrency: %w[ document_sequences ] do
    # Thread A issues and keeps its transaction open. Thread B must wait on the
    # proposal's row lock, then find it issued. Without the lock both would
    # issue it, and two numbers would be used.
    #
    # These rows are really committed. Truncating users would need every table
    # that references it, so the rows this example made are deleted by id,
    # children first, pass or fail.
    after do
      next unless @proposal

      AuditLog.where(auditable_type: "Proposal", auditable_id: @proposal.id).delete_all
      LeadActivity.where(lead_id: @proposal.lead_id).delete_all
      ProposalItem.where(proposal_id: @proposal.id).delete_all
      Proposal.where(id: @proposal.id).delete_all
      Lead.where(id: @proposal.lead_id).delete_all
      StaffMembership.where(user_id: @admin.id).delete_all
      User.where(id: @admin.id).delete_all
    end

    it "issues it once and uses one number" do
      admin = @admin = create(:user, :admin)
      proposal = @proposal = create(:proposal, created_by: admin, lead: create(:lead, stage: "new"), expires_on: Date.current + 30,
                                               items: [ {} ])
      a_issued = Queue.new
      a_release = Queue.new
      results = Queue.new

      thread_a = Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          Proposal.transaction do
            results << described_class.new(Proposal.find(proposal.id), actor: admin).call
            a_issued << true
            a_release.pop
          end
        end
      end.tap { it.report_on_exception = false }
      a_issued.pop(timeout: 10) or (thread_a.join(1); raise "thread A did not issue within 10 seconds")

      b_done = Queue.new
      thread_b = Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          results << described_class.new(Proposal.find(proposal.id), actor: admin).call
          b_done << true
        end
      end.tap { it.report_on_exception = false }

      sleep 0.3 # long enough for B's lock request to reach the database
      b_finished_first = !b_done.empty?
      a_release << true
      [ thread_a, thread_b ].each { it.join(10) or raise "a thread did not finish" }

      expect(b_finished_first).to be(false)
      expect([ results.pop, results.pop ]).to eq(%i[ issued already_issued ])
      expect(DocumentSequence.sole.last_value).to eq(1)
      expect(AuditLog.where(action: "proposal.issued").count).to eq(1)
      expect(proposal.reload.number).to eq("PRO-#{Time.current.year}-0001")
    end
  end

  describe "a decision on the original while its revision is issued",
           concurrency: %w[ proposal_acceptances email_deliveries document_sequences ] do
    # Thread A accepts the original and keeps its transaction open. Thread B
    # issues the revision and must wait on the original's row lock, then find it
    # accepted and refuse. Without that lock B would read the original as still
    # viewed and overwrite the recipient's acceptance with expired (F-54).
    #
    # These rows are really committed, so the ones this example made are
    # deleted by id, children first, pass or fail. This runs before the named
    # tables are truncated, so their rows that point at the others go first.
    after do
      next unless @original

      ids = Proposal.where(id: @original.id).or(Proposal.where(revision_of_id: @original.id)).ids
      AuditLog.where(auditable_id: ids).or(AuditLog.where(actor_id: @admin.id)).delete_all
      ProposalAcceptance.where(proposal_id: @original.id).delete_all
      EmailDelivery.delete_all
      LeadActivity.where(lead_id: @original.lead_id).delete_all
      ProposalItem.where(proposal_id: ids).delete_all
      Proposal.where(revision_of_id: @original.id).delete_all
      Proposal.where(id: @original.id).delete_all
      Lead.where(id: @original.lead_id).delete_all
      StaffMembership.where(user_id: @admin.id).delete_all
      User.where(id: @admin.id).delete_all
    end

    it "refuses the issue once the acceptance commits, and leaves the acceptance standing" do
      admin = @admin = create(:user, :admin)
      original = @original = create(:proposal, :viewed, created_by: admin)
      revision = issuable(lead: original.lead, revision_of: original, created_by: admin)
      form = { decision: "accepted", signer_name: "Aroha Ngata", signer_email: "aroha@example.test", terms_accepted: "1",
               snapshot_digest: original.snapshot_digest }
      a_decided = Queue.new
      a_release = Queue.new
      results = Queue.new

      thread_a = Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          Proposal.transaction do
            results << Crm::ProposalAcceptance.new(Proposal.find(original.id), form).call
            a_decided << true
            a_release.pop
          end
        end
      end.tap { it.report_on_exception = false }
      a_decided.pop(timeout: 10) or (thread_a.join(1); raise "thread A did not decide within 10 seconds")

      b_done = Queue.new
      thread_b = Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          results << described_class.new(Proposal.find(revision.id), actor: admin).call
          b_done << true
        end
      end.tap { it.report_on_exception = false }

      sleep 0.3 # long enough for B's lock request to reach the database
      b_finished_first = !b_done.empty?
      a_release << true
      [ thread_a, thread_b ].each { it.join(10) or raise "a thread did not finish" }

      expect(b_finished_first).to be(false)
      expect([ results.pop, results.pop ]).to eq(%i[ accepted invalid ])
      expect(original.reload).to have_attributes(status: "accepted", accepted_at: be_present, expired_at: nil)
      expect(ProposalAcceptance.where(proposal_id: original.id).pluck(:decision)).to eq([ "accepted" ])
      expect(AuditLog.where(action: %w[ proposal.issued proposal.expired ])).to be_empty
      expect(revision.reload).to have_attributes(status: "draft", number: nil)
      expect(DocumentSequence.count).to eq(0)
    end
  end
end
