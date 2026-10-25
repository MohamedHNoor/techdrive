class CreateOrganizationMemberships < ActiveRecord::Migration[8.1]
  def change
    create_table :organization_memberships, id: :uuid do |t|
      t.references :user, null: false, foreign_key: true, type: :uuid, index: false
      t.references :client_organization, null: false, foreign_key: true, type: :uuid, index: false
      t.string :role, null: false
      t.boolean :billing_contact, null: false, default: false
      t.boolean :approver, null: false, default: false
      t.datetime :deactivated_at

      t.timestamps
    end
    add_index :organization_memberships, %i[ user_id client_organization_id ], unique: true
    add_index :organization_memberships, %i[ client_organization_id role ]
    add_check_constraint :organization_memberships, "role IN ('owner', 'collaborator')", name: "organization_memberships_role_check"
  end
end
