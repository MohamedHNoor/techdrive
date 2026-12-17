class AddExpiryAndRevisionToProposals < ActiveRecord::Migration[8.1]
  def change
    # Feature 22d. When an issued proposal expired: the day after its expiry
    # date (ProposalExpiryJob), or when its revision was issued.
    add_column :proposals, :expired_at, :datetime
    add_check_constraint :proposals, "status <> 'expired' OR expired_at IS NOT NULL", name: "proposals_expired_check"

    # The proposal this draft was copied from (Crm::ProposalRevision). Unique,
    # so a proposal has at most one revision (owner decision, 2026-12-16).
    add_reference :proposals, :revision_of, type: :uuid, foreign_key: { to_table: :proposals }, index: { unique: true }
    add_check_constraint :proposals, "revision_of_id IS NULL OR revision_of_id <> id", name: "proposals_revision_of_check"
  end
end
