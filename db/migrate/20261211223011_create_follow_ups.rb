class CreateFollowUps < ActiveRecord::Migration[8.1]
  def change
    # Follow-ups on a lead (docs/database-schema.md §3, feature 20). A
    # follow-up is done when it has both a completion time and who completed
    # it. reminder_sent_at makes the hourly reminder go out once.
    create_table :follow_ups, id: :uuid do |t|
      t.references :lead, type: :uuid, null: false, foreign_key: true, index: true
      # The (assigned_to_id, completed_at, due_at) index below covers lookups by assignee.
      t.references :assigned_to, type: :uuid, null: false, foreign_key: { to_table: :users }, index: false
      t.datetime :due_at, null: false
      t.string :note
      t.datetime :completed_at
      t.references :completed_by, type: :uuid, foreign_key: { to_table: :users }, index: true
      t.datetime :reminder_sent_at

      t.timestamps
    end
    add_index :follow_ups, %i[ assigned_to_id completed_at due_at ]

    add_check_constraint :follow_ups, "(completed_at IS NULL) = (completed_by_id IS NULL)", name: "follow_ups_completion_check"
  end
end
