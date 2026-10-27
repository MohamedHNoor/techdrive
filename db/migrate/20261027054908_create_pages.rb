class CreatePages < ActiveRecord::Migration[8.1]
  SYSTEM_PAGES = [ %w[ home Home ], %w[ about About ], %w[ process Process ], %w[ pricing Pricing ],
                   %w[ contact Contact ], [ "privacy", "Privacy Policy" ], [ "terms", "Terms and Conditions" ] ].freeze

  def up
    # The public site's fixed pages (docs/database-schema.md §3). Created here so
    # every migrated database has them; Page.ensure_system_pages! covers schema loads.
    create_table :pages, id: :uuid do |t|
      t.string :slug, null: false
      t.string :title, null: false
      t.string :status, null: false, default: "draft"
      t.datetime :published_at
      t.string :seo_title
      t.string :seo_description
      t.boolean :system, null: false, default: false
      t.timestamps
    end
    add_index :pages, :slug, unique: true
    add_check_constraint :pages, "status IN ('draft', 'published')", name: "pages_status_check"

    SYSTEM_PAGES.each do |slug, title|
      execute <<~SQL
        INSERT INTO pages (slug, title, status, system, created_at, updated_at)
        VALUES (#{quote(slug)}, #{quote(title)}, 'draft', true, now(), now())
        ON CONFLICT (slug) DO NOTHING
      SQL
    end
  end

  def down
    drop_table :pages
  end

  private
    def quote(value) = connection.quote(value)
end
