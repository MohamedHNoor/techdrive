class CreateProposalMilestones < ActiveRecord::Migration[8.1]
  def change
    # A proposal's payment schedule (docs/database-schema.md §4, feature 21c,
    # ADR-031). A milestone splits the proposal's total by percentage, or has a
    # fixed amount when percentage_bps is NULL; one kind per schedule. The
    # model works out every amount and checks that the schedule adds up to the
    # total, so those rules are not constraints here.
    create_table :proposal_milestones, id: :uuid do |t|
      t.references :proposal, type: :uuid, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.integer :position, null: false
      t.string :title, null: false
      t.text :description
      t.date :due_on
      t.integer :percentage_bps
      t.bigint :amount_cents, null: false

      t.timestamps
    end
    # Not unique: a save renumbers milestones, and order only needs to be stable.
    add_index :proposal_milestones, %i[ proposal_id position ]

    add_check_constraint :proposal_milestones, "percentage_bps BETWEEN 1 AND 10000", name: "proposal_milestones_percentage_bps_check"
    add_check_constraint :proposal_milestones, "amount_cents >= 0", name: "proposal_milestones_amount_cents_check"
  end
end
