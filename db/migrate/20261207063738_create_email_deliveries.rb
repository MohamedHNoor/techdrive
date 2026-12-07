class CreateEmailDeliveries < ActiveRecord::Migration[8.1]
  def change
    # One row per tracked email (docs/database-schema.md §3, ADR-018). The
    # record is polymorphic, so it has no foreign key.
    create_table :email_deliveries, id: :uuid do |t|
      t.string :mailer, null: false
      t.string :action, null: false
      t.string :recipient, null: false
      t.string :subject
      t.references :record, type: :uuid, polymorphic: true, index: true
      t.string :status, null: false, default: "queued"
      t.string :provider_message_id
      t.integer :attempts, null: false, default: 0
      t.datetime :sent_at
      t.datetime :delivered_at
      t.datetime :failed_at
      t.string :error_class
      t.string :error_message

      t.timestamps
    end
    add_index :email_deliveries, %i[ status created_at ]
    add_index :email_deliveries, :provider_message_id, unique: true, where: "provider_message_id IS NOT NULL"

    add_check_constraint :email_deliveries, "status IN ('queued', 'sent', 'delivered', 'bounced', 'complained', 'failed')",
                         name: "email_deliveries_status_check"
    add_check_constraint :email_deliveries, "attempts >= 0", name: "email_deliveries_attempts_check"
  end
end
