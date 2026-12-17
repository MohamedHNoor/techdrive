module Crm
  # Issues a draft proposal (docs/architecture.md §6.3, feature 22a). Under the
  # proposal's row lock it checks the proposal is still a draft that can be
  # issued, takes the next number in the same transaction (so a refused or
  # failed issue uses none, ADR-014), freezes the snapshot of the terms with its
  # digest (ADR-013) and records the issue. A lead at an early stage moves to
  # Proposal sent (owner decision, 2026-12-14). A revision (feature 22d) can't
  # be issued once its original was accepted, and issuing it closes an original
  # still open, so the recipient has one live link (owner decision,
  # 2026-12-16). Once committed, the PDF job stores the PDF and has it emailed.
  class ProposalIssuance
    EARLY_STAGES = %w[ new contacted qualified ].freeze

    # The original this issue closed, if it was a revision of one still open.
    attr_reader :closed_original

    def initialize(proposal, actor:)
      @proposal = proposal
      @actor = actor
    end

    # :issued, :already_issued, or :invalid with the reasons on the proposal's errors.
    def call
      result = proposal.with_lock do
        # The lock reloads the proposal and its lines, so everything below reads the committed row.
        next :already_issued unless proposal.draft?

        original = lock_original
        lock_parties
        next :invalid unless proposal.valid?(:issue)

        issue
        close(original) if original&.sent? || original&.viewed?
        :issued
      end
      enqueue_pdf if result == :issued
      result
    end

    private
      attr_reader :proposal, :actor

      # A revision's original is locked before the issuing rules read its
      # status, so a decision on it either commits first and is seen, or waits
      # for the issue and finds the link closed. The lock order is revision,
      # original, lead, client; nothing locks an original before its revision.
      def lock_original = proposal.revision_of&.lock!

      def close(original)
        original.update!(status: "expired", expired_at: proposal.issued_at)
        AuditLog.record!(action: "proposal.expired", actor:, auditable: original, client_organization: original.client_organization,
                         metadata: { "number" => original.number, "reason" => "revised", "revision_id" => proposal.id,
                                     "revision_number" => proposal.number })
        @closed_original = original
      end

      def issue
        issued_at = Time.current
        proposal.assign_attributes(number: Documents::NumberAllocator.call(:proposal), issued_at:, status: "sent")
        proposal.snapshot = ProposalSnapshot.build(proposal)
        proposal.snapshot_digest = ProposalSnapshot.digest(proposal.snapshot)
        proposal.save!

        AuditLog.record!(action: "proposal.issued", actor:, auditable: proposal, client_organization: proposal.client_organization,
                         metadata: { "number" => proposal.number, "snapshot_digest" => proposal.snapshot_digest })
        record_on_lead(issued_at) if proposal.lead
      end

      # The lead and client are locked before the archived check, so an archive
      # that commits first is refused as :invalid, and one that starts later waits
      # for the issue. The lock order is proposal, lead, client.
      def lock_parties
        proposal.lead&.lock!
        proposal.client_organization&.lock!
      end

      # The lead is still locked from lock_parties, so its stage is current and a move made meanwhile is never undone.
      def record_on_lead(issued_at)
        lead = proposal.lead
        lead.lead_activities.create!(kind: "proposal", actor:, occurred_at: issued_at, body: proposal.title,
                                     metadata: { "event" => "issued", "proposal_id" => proposal.id, "number" => proposal.number })
        return unless EARLY_STAGES.include?(lead.stage)

        # An archived lead was refused before the issue, so a refusal here is a bug.
        lead.change_stage("proposal_sent", by: actor) or raise ActiveRecord::RecordInvalid, lead
      end

      # A queue that is down or refuses the job is reported; the issue stands,
      # and the download renders the PDF from the snapshot until it is stored.
      def enqueue_pdf
        GenerateDocumentPdfJob.perform_later(proposal) || raise(ActiveJob::EnqueueError, "The PDF job was not enqueued")
      rescue ActiveJob::EnqueueError, SolidQueue::Job::EnqueueError => error
        Rails.error.report(error)
        nil
      end
  end
end
