class AddIssueColumnsToProposals < ActiveRecord::Migration[8.1]
  def change
    # Issuing a proposal (docs/database-schema.md §4, feature 22a, ADR-013 and
    # ADR-014): the number, the issue time and the frozen snapshot of the terms
    # with its SHA-256 digest. Numbers are assigned only at issue, so drafts
    # have none and the index is unique among issued proposals only.
    add_column :proposals, :number, :string
    add_column :proposals, :issued_at, :datetime
    add_column :proposals, :snapshot, :jsonb
    add_column :proposals, :snapshot_digest, :string
    add_index :proposals, :number, unique: true, where: "number IS NOT NULL"

    # Every PRD status from here on; the model's enum gains each one with the
    # sub-feature that reaches it (22b viewed, 22c accepted and rejected, 22d expired).
    remove_check_constraint :proposals, "status::text = 'draft'::text", name: "proposals_status_check"
    add_check_constraint :proposals, "status IN ('draft', 'sent', 'viewed', 'accepted', 'rejected', 'expired')",
                         name: "proposals_status_check"
    add_check_constraint :proposals,
                         "status = 'draft' OR (number IS NOT NULL AND issued_at IS NOT NULL AND snapshot IS NOT NULL " \
                         "AND snapshot_digest IS NOT NULL)",
                         name: "proposals_issued_check"
  end
end
