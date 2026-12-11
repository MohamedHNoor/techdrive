class CreateNotifications < ActiveRecord::Migration[8.1]
  EVENTS = %w[ lead.assigned enquiry.received project.assigned message.created milestone.submitted
               milestone.approved change_request.submitted invoice.issued payment.received invoice.overdue ].freeze

  def change
    # In-app notifications (docs/database-schema.md §4, feature 19b). Feature
    # 19b sends the first two events; later features send the others. A user's
    # notifications go with the user; actors are never deleted.
    create_table :notifications, id: :uuid do |t|
      t.references :recipient, type: :uuid, null: false, foreign_key: { to_table: :users, on_delete: :cascade }, index: false
      t.references :actor, type: :uuid, foreign_key: { to_table: :users }, index: true
      t.string :event, null: false
      t.references :notifiable, type: :uuid, polymorphic: true, null: false, index: false
      t.jsonb :params, null: false, default: {}
      t.datetime :read_at

      t.timestamps
    end
    add_index :notifications, %i[ recipient_id read_at created_at ]
    add_index :notifications, %i[ notifiable_type notifiable_id ]

    add_check_constraint :notifications, "event IN (#{EVENTS.map { "'#{it}'" }.join(', ')})",
                         name: "notifications_event_check"
  end
end
