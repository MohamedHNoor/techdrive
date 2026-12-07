class CompleteClientOrganizations < ActiveRecord::Migration[8.1]
  def change
    # The P3 organisation fields (docs/database-schema.md, client_organizations).
    change_table :client_organizations, bulk: true do |t|
      t.string :billing_email
      t.string :phone
      t.string :address_line1
      t.string :address_line2
      t.string :city
      t.string :region
      t.string :postal_code
      t.string :tax_identifier
      t.text :notes
      t.datetime :archived_at
    end

    # Archive and restore set both columns together, so archived_at is present exactly when the status is archived.
    reversible do |direction|
      direction.up { execute "UPDATE client_organizations SET archived_at = updated_at WHERE status = 'archived'" }
    end
    add_check_constraint :client_organizations, "(status = 'archived') = (archived_at IS NOT NULL)",
                         name: "client_organizations_archived_check"

    # Who sent a contact's invitation; feature 17b fills it in.
    add_reference :organization_memberships, :invited_by, type: :uuid, foreign_key: { to_table: :users }, index: true
  end
end
