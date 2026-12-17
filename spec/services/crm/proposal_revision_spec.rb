require "rails_helper"

RSpec.describe Crm::ProposalRevision do
  let(:actor) { world.staff_sam }

  def revise(original, by: actor) = described_class.new(Proposal.find(original.id), actor: by)
  def revisions = AuditLog.where(action: "proposal.revised")
  def lines(proposal) = proposal.proposal_items.map { it.attributes.slice("position", "description", "quantity", "unit_amount_cents", "amount_cents") }

  def schedule(proposal)
    proposal.proposal_milestones.map { it.attributes.slice("position", "title", "description", "due_on", "percentage_bps", "amount_cents") }
  end

  describe "a revisable proposal" do
    let(:original) do
      create(:proposal, :viewed, title: "Clinic booking system", scope: "Booking and reminders", deliverables: "A web app",
                                 timeline: "Six weeks", billing_model: "milestone", currency: "USD", tax_rate_percent: "12.5",
                                 tax_label: "Sales tax", payment_terms: "14 days", terms_and_conditions: "Our standard terms",
                                 expires_on: Date.current + 10,
                                 items: [ { description: "Design", quantity: "2.5", unit_amount: "120.00" },
                                          { description: "Build", quantity: "1", unit_amount: "3333.33" } ],
                                 milestones: [ { percentage: "30", description: "Kick-off", due_on: Date.current + 7 },
                                               { percentage: "70" } ])
    end

    it "copies its terms, lines and milestones into a new draft linked to it" do
      service = revise(original)

      expect(service.call).to eq(:revised)
      revision = Proposal.find(service.revision.id)
      expect(revision.attributes.slice(*described_class::FIELDS)).to eq(original.attributes.slice(*described_class::FIELDS))
      expect(revision).to have_attributes(status: "draft", revision_of: original, created_by: actor, milestone_split: "percentage",
                                          subtotal_cents: original.subtotal_cents, tax_cents: original.tax_cents,
                                          total_cents: original.total_cents)
      expect(lines(revision)).to eq(lines(original))
      expect(schedule(revision)).to eq(schedule(original))
    end

    it "copies nothing that belongs to the issue or the decision, and leaves the original as it was" do
      before = original.reload.attributes

      revision = revise(original).tap(&:call).revision.reload

      expect(revision).to have_attributes(number: nil, issued_at: nil, snapshot: nil, snapshot_digest: nil, first_viewed_at: nil,
                                          accepted_at: nil, rejected_at: nil, expired_at: nil, revision: nil)
      expect(revision.pdf).not_to be_attached
      expect(original.reload.attributes).to eq(before)
    end

    it "records the revision against the original" do
      revision = revise(original).tap(&:call).revision

      expect(revisions.sole).to have_attributes(actor:, auditable: original, client_organization: nil,
                                                metadata: { "number" => original.number, "revision_id" => revision.id })
    end

    it "answers a second request with the revision already made" do
      first = revise(original).tap(&:call).revision
      second = revise(original, by: world.admin)

      expect(second.call).to eq(:existing)
      expect(second.revision).to eq(first)
      expect(Proposal.where(revision_of: original).count).to eq(1)
      expect(revisions.count).to eq(1)
    end
  end

  it "copies a fixed-amount schedule as fixed amounts" do
    original = create(:proposal, :issued, billing_model: "milestone", milestone_split: "amount",
                                          milestones: [ { amount: "600.00" }, { amount: "400.00" } ])

    revision = revise(original).tap(&:call).revision.reload

    expect(revision.milestone_split).to eq("amount")
    expect(schedule(revision)).to eq(schedule(original))
    expect(revision.proposal_milestones.map(&:percentage_bps)).to eq([ nil, nil ])
  end

  it "revises a sent, viewed, rejected or expired proposal" do
    %i[ issued viewed rejected expired ].each do |state|
      expect(revise(create(:proposal, state)).call).to eq(:revised)
    end
  end

  it "records the organisation of a client's proposal" do
    original = create(:proposal, :for_organization, :issued)

    revise(original).call

    expect(revisions.sole.client_organization).to eq(original.client_organization)
  end

  it "refuses a draft or an accepted proposal, writing nothing" do
    [ create(:proposal), create(:proposal, :accepted) ].each do |original|
      service = revise(original)

      expect { expect(service.call).to eq(:not_revisable) }.not_to change(Proposal, :count)
      expect(service.revision).to be_nil
    end
    expect(revisions).to be_empty
  end

  it "refuses a proposal whose lead or client is archived, with the restore message" do
    lead_proposal = create(:proposal, :rejected).tap { it.lead.archive!(by: world.admin) }
    client_proposal = create(:proposal, :for_organization, :expired).tap { it.client_organization.archive! }

    { lead_proposal => Proposal::RESTORE_LEAD, client_proposal => Proposal::RESTORE_CLIENT }.each do |original, message|
      service = revise(original)

      expect { expect(service.call).to eq(:invalid) }.not_to change(Proposal, :count)
      expect(service.revision.errors[:base]).to eq([ message ])
    end
    expect(revisions).to be_empty
  end

  describe "two revisions of the same proposal at once",
           concurrency: %w[ proposal_acceptances proposal_items proposal_milestones audit_logs ] do
    # Thread A revises and keeps its transaction open. Thread B must wait on the
    # original's row lock, then find A's revision. Without the lock both would
    # see no revision, and the unique index would refuse one with an error.
    #
    # These rows are really committed, so the ones this example made are
    # deleted by id, children first, pass or fail. This runs before the named
    # tables are truncated, so their rows that point at the others go first.
    after do
      next unless @original

      AuditLog.where(auditable_id: @original.id).delete_all
      ProposalAcceptance.where(proposal_id: @original.id).delete_all
      Proposal.where(revision_of_id: @original.id).delete_all
      Proposal.where(id: @original.id).delete_all
      Lead.where(id: @original.lead_id).delete_all
      StaffMembership.where(user_id: @admin.id).delete_all
      User.where(id: @admin.id).delete_all
    end

    # Only records made here: SpecWorld's users would be committed and left behind.
    it "makes one revision and answers the other with it" do
      admin = @admin = create(:user, :admin)
      original = @original = create(:proposal, :rejected, created_by: admin)
      a_revised = Queue.new
      a_release = Queue.new
      results = Queue.new

      thread_a = Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          Proposal.transaction do
            results << revise(original, by: admin).call
            a_revised << true
            a_release.pop
          end
        end
      end.tap { it.report_on_exception = false }
      a_revised.pop(timeout: 10) or (thread_a.join(1); raise "thread A did not revise within 10 seconds")

      b_done = Queue.new
      thread_b = Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          results << revise(original, by: admin).call
          b_done << true
        end
      end.tap { it.report_on_exception = false }

      sleep 0.3 # long enough for B's lock request to reach the database
      b_finished_first = !b_done.empty?
      a_release << true
      [ thread_a, thread_b ].each { it.join(10) or raise "a thread did not finish" }

      expect(b_finished_first).to be(false)
      expect([ results.pop, results.pop ]).to eq(%i[ revised existing ])
      expect(Proposal.where(revision_of_id: original.id).count).to eq(1)
      expect(AuditLog.where(auditable_id: original.id, action: "proposal.revised").count).to eq(1)
    end
  end
end
