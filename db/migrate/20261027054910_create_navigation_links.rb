class CreateNavigationLinks < ActiveRecord::Migration[8.1]
  def change
    # Public header and footer links (docs/database-schema.md §3).
    create_table :navigation_links, id: :uuid do |t|
      t.string :location, null: false
      t.string :label, null: false
      t.string :url, null: false
      t.integer :position, null: false
      t.boolean :new_tab, null: false, default: false
      t.string :status, null: false, default: "draft"
      t.timestamps
    end
    add_index :navigation_links, %i[ location position ]
    add_check_constraint :navigation_links, "location IN ('header', 'footer')", name: "navigation_links_location_check"
    add_check_constraint :navigation_links, "status IN ('draft', 'published')", name: "navigation_links_status_check"
  end
end
