class AddAssignedToToLeads < ActiveRecord::Migration[8.1]
  def change
    # Assignment's part of extend_leads_for_crm (docs/database-schema.md §3,
    # feature 19b): the one staff member a lead is assigned to. Users are never
    # deleted, so the foreign key keeps the default restrict behaviour.
    add_reference :leads, :assigned_to, type: :uuid, foreign_key: { to_table: :users }, index: false
    add_index :leads, %i[ assigned_to_id stage ]
  end
end
