class CreateFaqs < ActiveRecord::Migration[8.1]
  # Frequently asked questions (docs/database-schema.md §3, P2-11). The answer
  # is Action Text, so it has no column here.
  def change
    create_table :faqs, id: :uuid do |t|
      t.string :question, null: false
      t.integer :position, null: false
      t.string :status, null: false, default: "draft"
      t.timestamps
    end
    add_index :faqs, %i[ status position ]
    add_check_constraint :faqs, "status IN ('draft', 'published')", name: "faqs_status_check"
  end
end
