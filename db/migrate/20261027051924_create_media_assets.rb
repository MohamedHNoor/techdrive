class CreateMediaAssets < ActiveRecord::Migration[8.1]
  def change
    # Images for public content; the file is on the public storage service.
    create_table :media_assets, id: :uuid do |t|
      t.string :title, null: false
      t.string :alt_text
      t.boolean :decorative, null: false, default: false
      t.references :uploaded_by, type: :uuid, foreign_key: { to_table: :users, on_delete: :restrict }
      t.timestamps
    end
    add_index :media_assets, :created_at
  end
end
