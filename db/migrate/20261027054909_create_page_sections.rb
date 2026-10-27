class CreatePageSections < ActiveRecord::Migration[8.1]
  KINDS = %w[ hero intro highlights services featured_portfolio process_steps reasons testimonials faqs cta text ].freeze

  def change
    # Ordered content blocks of a page; `body` is Action Text (no column).
    create_table :page_sections, id: :uuid do |t|
      t.references :page, type: :uuid, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.string :kind, null: false
      t.integer :position, null: false
      t.string :status, null: false, default: "draft"
      t.string :heading
      t.string :subheading
      t.string :cta_label
      t.string :cta_url
      t.string :secondary_cta_label
      t.string :secondary_cta_url
      t.references :media_asset, type: :uuid, foreign_key: { on_delete: :restrict }
      t.jsonb :items, null: false, default: []
      t.timestamps
    end
    add_index :page_sections, %i[ page_id position ]
    add_check_constraint :page_sections, "kind IN (#{KINDS.map { "'#{it}'" }.join(", ")})", name: "page_sections_kind_check"
    add_check_constraint :page_sections, "status IN ('draft', 'published')", name: "page_sections_status_check"
  end
end
