class AddConversionToLeads < ActiveRecord::Migration[8.1]
  def change
    # Lead conversion's part of extend_leads_for_crm (docs/database-schema.md §3,
    # feature 23). Several leads may convert into one organisation, so its index
    # is not unique. Users and organisations are never deleted, so both foreign
    # keys keep the default restrict behaviour.
    add_column :leads, :converted_at, :datetime
    add_reference :leads, :converted_by, type: :uuid, foreign_key: { to_table: :users }
    add_reference :leads, :client_organization, type: :uuid, foreign_key: true
    # A converted lead is Won, and says who converted it into which organisation.
    add_check_constraint :leads,
      "converted_at IS NULL OR (stage = 'won' AND client_organization_id IS NOT NULL AND converted_by_id IS NOT NULL)",
      name: "leads_converted_check"
  end
end
