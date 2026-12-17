module Crm
  # Copies an issued proposal into a new draft linked by revision_of (feature
  # 22d, P3-14), so staff can change terms that are frozen once issued
  # (ADR-013). The original stays as issued history. Only a proposal that
  # wasn't accepted can be revised, and only once: a second request gets the
  # revision already made (owner decisions, 2026-12-16). Issuing the revision
  # later closes an original still open (Crm::ProposalIssuance).
  class ProposalRevision
    # The proposal fields a revision starts from. The original's columns are
    # frozen since issue, so they match its snapshot. Never the number, issue
    # and decision times, snapshot, digest or status: the copy is a new draft.
    FIELDS = %w[ title recipient_name recipient_email scope deliverables timeline billing_model currency tax_rate_bps tax_label
                 payment_terms terms_and_conditions expires_on lead_id client_organization_id ].freeze
    ITEM_FIELDS = %w[ description quantity unit_amount_cents ].freeze
    # Both the percentage and the amount: the copy keeps the original's split,
    # and the model works the amounts out again from whichever it uses.
    MILESTONE_FIELDS = %w[ title description due_on percentage_bps amount_cents ].freeze

    attr_reader :revision

    def initialize(original, actor:)
      @original = original
      @actor = actor
    end

    # :revised with the new draft, :existing with the revision already made,
    # :not_revisable (a draft or an accepted proposal), or :invalid with the
    # reason on the revision's errors (an archived lead or client).
    def call
      original.with_lock do
        # The lock reloads the original, so its status and revision are read from the committed row.
        @revision = original.revision
        next :existing if revision
        next :not_revisable unless original.revisable?

        @revision = copy
        next :invalid unless revision.save

        AuditLog.record!(action: "proposal.revised", actor:, auditable: original, client_organization: original.client_organization,
                         metadata: { "number" => original.number, "revision_id" => revision.id })
        :revised
      end
    end

    private
      attr_reader :original, :actor

      def copy
        Proposal.new(original.attributes.slice(*FIELDS)).tap do |draft|
          draft.assign_attributes(revision_of: original, created_by: actor, milestone_split: original.milestone_split)
          original.proposal_items.each { draft.proposal_items.build(it.attributes.slice(*ITEM_FIELDS)) }
          original.proposal_milestones.each { draft.proposal_milestones.build(it.attributes.slice(*MILESTONE_FIELDS)) }
        end
      end
  end
end
