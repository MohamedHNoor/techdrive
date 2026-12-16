module Crm
  # The recipient's decision on an issued proposal (docs/architecture.md §6.3,
  # OD-06 steps 4 to 6, feature 22c). Under the proposal's row lock it checks
  # the proposal is still open for review, sent or viewed and not past its
  # expiry date, and that the terms the recipient was shown are the terms
  # issued. It then writes the one decision row, moves the proposal to accepted
  # or rejected and records it. The status change closes every review link.
  # Once committed, the agency inbox is emailed.
  class ProposalAcceptance
    # A stored snapshot that no longer hashes to its digest: the issued terms
    # were changed behind the model's back, so nothing may be decided on them.
    class TermsChanged < StandardError; end

    DECISIONS = %w[ accepted rejected ].freeze

    # The decision row built from the form, with its errors when :invalid.
    attr_reader :acceptance

    # `attributes` are the form's values: decision, signer_name, signer_email,
    # terms_accepted, reason and snapshot_digest, the digest of the terms shown.
    def initialize(proposal, attributes)
      @proposal = proposal
      @attributes = attributes.to_h.symbolize_keys
    end

    # :accepted, :rejected, :invalid with the reasons on #acceptance, or
    # :unavailable when the proposal can no longer be decided on these terms.
    def call
      result = proposal.with_lock do
        # The lock reloads the proposal, so everything below reads the committed row.
        next :unavailable unless proposal.open_for_review? && shown_terms_issued? && issued_terms_intact?

        @acceptance = build_acceptance
        next :invalid unless acceptance.valid?

        decide
        acceptance.decision.to_sym
      end
      # After the commit, so a decision that rolled back never emails.
      ProposalMailer.deliver_decision(acceptance) if DECISIONS.include?(result.to_s)
      result
    end

    private
      attr_reader :proposal, :attributes

      def shown_terms_issued? = attributes[:snapshot_digest].to_s == proposal.snapshot_digest

      def issued_terms_intact?
        return true if ProposalSnapshot.digest(proposal.snapshot) == proposal.snapshot_digest

        Rails.error.report(TermsChanged.new("Proposal #{proposal.id}'s snapshot no longer matches its digest"))
        false
      end

      # A reason is kept only for a rejection, and the tick box matters only for an acceptance.
      def build_acceptance
        decision = attributes[:decision]
        ::ProposalAcceptance.new(proposal:, decision:, signer_name: attributes[:signer_name], signer_email: attributes[:signer_email],
                                 terms_accepted: attributes[:terms_accepted], reason: (attributes[:reason] if decision == "rejected"),
                                 snapshot_digest: proposal.snapshot_digest, ip_address: Current.ip_address,
                                 user_agent: Current.user_agent, decided_at: Time.current)
      end

      def decide
        acceptance.save!
        decided_at_column = acceptance.accepted? ? :accepted_at : :rejected_at
        proposal.update!(status: acceptance.decision, decided_at_column => acceptance.decided_at)
        AuditLog.record!(action: "proposal.#{acceptance.decision}", actor_label: "recipient", auditable: proposal,
                         client_organization: proposal.client_organization,
                         metadata: { "number" => proposal.number, "snapshot_digest" => acceptance.snapshot_digest,
                                     "proposal_acceptance_id" => acceptance.id, "signer_name" => acceptance.signer_name,
                                     "signer_email" => acceptance.signer_email })
      end
  end
end
