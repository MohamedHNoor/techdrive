class AddPipelineFieldsToLeads < ActiveRecord::Migration[8.1]
  def change
    # The pipeline's part of extend_leads_for_crm (docs/database-schema.md §3,
    # feature 19a). A lead has a lost reason exactly while it is Lost. There is
    # no position column: pipeline columns list their leads newest first.
    add_column :leads, :lost_reason, :string
    add_column :leads, :archived_at, :datetime

    add_check_constraint :leads, "(stage = 'lost') = (lost_reason IS NOT NULL)", name: "leads_lost_reason_check"
  end
end
