class CreateUsers < ActiveRecord::Migration[8.1]
  def change
    create_table :users, id: :uuid do |t|
      t.string :email_address, null: false
      t.string :password_digest, null: false
      t.string :name, null: false
      t.string :time_zone, null: false, default: "Pacific/Auckland"
      t.datetime :invitation_sent_at
      t.datetime :invitation_accepted_at
      t.datetime :last_sign_in_at
      t.datetime :deactivated_at

      t.timestamps
    end
    add_index :users, "lower(email_address)", unique: true, name: "index_users_on_lower_email_address"
  end
end
