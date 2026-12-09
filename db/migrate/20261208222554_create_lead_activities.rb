class CreateLeadActivities < ActiveRecord::Migration[8.1]
  KINDS = %w[ note call email meeting stage_change assignment proposal conversion system ].freeze

  def change
    # A lead's activity timeline (docs/database-schema.md §3). Feature 18 writes
    # notes; later features add the other kinds. Leads and users are never
    # deleted, so both foreign keys keep the default restrict behaviour.
    create_table :lead_activities, id: :uuid do |t|
      t.references :lead, type: :uuid, null: false, foreign_key: true, index: false
      t.references :actor, type: :uuid, foreign_key: { to_table: :users }, index: true
      t.string :kind, null: false
      t.text :body
      t.jsonb :metadata, null: false, default: {}
      t.datetime :occurred_at, null: false

      t.timestamps
    end
    add_index :lead_activities, %i[ lead_id occurred_at ]

    add_check_constraint :lead_activities, "kind IN (#{KINDS.map { "'#{it}'" }.join(', ')})",
                         name: "lead_activities_kind_check"
  end
end
