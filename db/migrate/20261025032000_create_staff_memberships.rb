class CreateStaffMemberships < ActiveRecord::Migration[8.1]
  def change
    create_table :staff_memberships, id: :uuid do |t|
      t.references :user, null: false, foreign_key: true, type: :uuid, index: { unique: true }
      t.string :role, null: false
      t.string :job_title
      t.boolean :can_manage_leads, null: false, default: false
      t.boolean :can_manage_content, null: false, default: false
      t.boolean :can_view_finance, null: false, default: false
      t.boolean :can_manage_finance, null: false, default: false
      t.datetime :deactivated_at

      t.timestamps
    end
    add_check_constraint :staff_memberships, "role IN ('admin', 'staff')", name: "staff_memberships_role_check"
    add_check_constraint :staff_memberships, "NOT can_manage_finance OR can_view_finance",
      name: "staff_memberships_manage_finance_requires_view_finance"
  end
end
