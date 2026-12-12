class CreateProposals < ActiveRecord::Migration[8.1]
  def change
    # Proposal drafts (docs/database-schema.md §4, feature 21b). A proposal
    # belongs to a lead or a client organisation (A-08). Totals are worked out
    # by the model from the lines on every save. Feature 22 adds the issue
    # columns (number, snapshot, digest, decision times, revision_of_id) and
    # widens proposals_status_check to every PRD status.
    create_table :proposals, id: :uuid do |t|
      t.references :lead, type: :uuid, foreign_key: true, index: true
      t.references :client_organization, type: :uuid, foreign_key: true, index: true
      t.string :title, null: false
      t.string :recipient_name, null: false
      t.string :recipient_email, null: false
      t.text :scope
      t.text :deliverables
      t.text :timeline
      t.string :billing_model, null: false
      t.string :currency, null: false
      t.bigint :subtotal_cents, null: false, default: 0
      t.bigint :tax_cents, null: false, default: 0
      t.bigint :total_cents, null: false, default: 0
      t.integer :tax_rate_bps
      t.string :tax_label
      t.text :payment_terms
      t.text :terms_and_conditions
      t.date :expires_on
      t.string :status, null: false, default: "draft"
      t.references :created_by, type: :uuid, null: false, foreign_key: { to_table: :users }, index: true

      t.timestamps
    end

    add_check_constraint :proposals, "lead_id IS NOT NULL OR client_organization_id IS NOT NULL", name: "proposals_party_check"
    add_check_constraint :proposals, "billing_model IN ('fixed_price', 'milestone', 'hourly')", name: "proposals_billing_model_check"
    add_check_constraint :proposals, "currency IN ('NZD', 'USD')", name: "proposals_currency_check"
    add_check_constraint :proposals, "subtotal_cents >= 0 AND tax_cents >= 0 AND total_cents >= 0", name: "proposals_totals_check"
    add_check_constraint :proposals, "tax_rate_bps BETWEEN 0 AND 10000", name: "proposals_tax_rate_bps_check"
    add_check_constraint :proposals, "status = 'draft'", name: "proposals_status_check"

    # Lines are deleted with their proposal, which only happens to drafts.
    create_table :proposal_items, id: :uuid do |t|
      t.references :proposal, type: :uuid, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.integer :position, null: false
      t.string :description, null: false
      t.decimal :quantity, precision: 10, scale: 2, null: false
      t.bigint :unit_amount_cents, null: false
      t.bigint :amount_cents, null: false

      t.timestamps
    end
    # Not unique: a save renumbers lines, and order only needs to be stable.
    add_index :proposal_items, %i[ proposal_id position ]

    add_check_constraint :proposal_items, "quantity > 0", name: "proposal_items_quantity_check"
    add_check_constraint :proposal_items, "unit_amount_cents >= 0", name: "proposal_items_unit_amount_cents_check"
  end
end
