class CreateProposalAcceptances < ActiveRecord::Migration[8.1]
  def change
    # Feature 22c: the recipient's one decision on an issued proposal (OD-06
    # steps 4 and 5), a click-to-accept record, not an electronic signature.
    # The row never changes once written, so it has no updated_at, like
    # audit_logs. The portal feature that lets a signed-in client decide adds
    # user_id (docs/database-schema.md).
    create_table :proposal_acceptances, id: :uuid do |t|
      t.references :proposal, null: false, type: :uuid, foreign_key: true, index: { unique: true }
      t.string :decision, null: false
      t.string :signer_name, null: false
      t.string :signer_email, null: false
      t.text :reason
      t.string :snapshot_digest, null: false
      t.inet :ip_address
      t.string :user_agent
      t.datetime :decided_at, null: false
      t.datetime :created_at, null: false

      t.check_constraint "decision IN ('accepted', 'rejected')", name: "proposal_acceptances_decision_check"
      t.check_constraint "decision = 'rejected' OR reason IS NULL", name: "proposal_acceptances_reason_check"
    end

    # When the decision was made. A decided proposal always has its time.
    add_column :proposals, :accepted_at, :datetime
    add_column :proposals, :rejected_at, :datetime
    add_check_constraint :proposals, "status <> 'accepted' OR accepted_at IS NOT NULL", name: "proposals_accepted_check"
    add_check_constraint :proposals, "status <> 'rejected' OR rejected_at IS NOT NULL", name: "proposals_rejected_check"
  end
end
