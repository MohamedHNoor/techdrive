class CreateSiteSettings < ActiveRecord::Migration[8.1]
  def change
    # Agency details for the public site; one row (docs/database-schema.md §3).
    # Billing columns arrive with feature 35.
    create_table :site_settings, id: :uuid do |t|
      t.boolean :singleton, null: false, default: true
      t.string :agency_name, null: false
      t.string :tagline
      t.string :contact_email
      t.string :phone
      t.text :address
      t.jsonb :social_links, null: false, default: []
      t.text :footer_text
      t.string :default_seo_title
      t.string :default_seo_description
      t.string :time_zone, null: false, default: "Pacific/Auckland"
      t.timestamps
    end
    add_index :site_settings, :singleton, unique: true
    add_check_constraint :site_settings, "singleton = true", name: "site_settings_singleton_check"
  end
end
