class CreateSessions < ActiveRecord::Migration[8.1]
  def change
    create_table :sessions, id: :uuid do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, type: :uuid, index: false
      t.string :ip_address
      t.string :user_agent
      t.datetime :last_active_at, null: false
      t.string :mfa_code_digest
      t.datetime :mfa_code_sent_at
      t.integer :mfa_code_attempts, null: false, default: 0
      t.datetime :mfa_verified_at

      t.timestamps
    end
    add_index :sessions, %i[ user_id last_active_at ]
  end
end
