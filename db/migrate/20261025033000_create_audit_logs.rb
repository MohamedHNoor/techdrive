# client_organization_id (feature 6) and project_id (P4) are added with their
# foreign keys once those tables exist.
class CreateAuditLogs < ActiveRecord::Migration[8.1]
  def change
    create_table :audit_logs, id: :uuid do |t|
      t.references :actor, foreign_key: { to_table: :users }, type: :uuid, index: false
      t.string :actor_label, null: false
      t.string :action, null: false
      t.references :auditable, polymorphic: true, type: :uuid, index: false
      t.string :visibility, null: false, default: "internal"
      t.jsonb :metadata, null: false, default: {}
      t.inet :ip_address
      t.string :user_agent
      t.string :request_id
      t.datetime :created_at, null: false
    end
    add_index :audit_logs, %i[ auditable_type auditable_id created_at ]
    add_index :audit_logs, %i[ actor_id created_at ]
    add_index :audit_logs, :action
    add_check_constraint :audit_logs, "actor_label IN ('user', 'system', 'stripe', 'resend')", name: "audit_logs_actor_label_check"
    add_check_constraint :audit_logs, "visibility IN ('internal', 'client')", name: "audit_logs_visibility_check"
  end
end
