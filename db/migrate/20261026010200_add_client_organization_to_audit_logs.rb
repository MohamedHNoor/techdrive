class AddClientOrganizationToAuditLogs < ActiveRecord::Migration[8.1]
  def change
    add_reference :audit_logs, :client_organization, type: :uuid, foreign_key: true, index: false
    add_index :audit_logs, %i[ client_organization_id created_at ]
  end
end
