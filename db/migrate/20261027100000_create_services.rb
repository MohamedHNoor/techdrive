class CreateServices < ActiveRecord::Migration[8.1]
  PRD_SERVICES = [ [ "business-websites", "Business websites" ], [ "custom-web-applications", "Custom web applications" ],
                   [ "saas-development", "SaaS development" ], [ "e-commerce-development", "E-commerce development" ],
                   [ "client-portals-and-dashboards", "Client portals and dashboards" ], [ "api-integrations", "API integrations" ],
                   [ "website-maintenance-and-support", "Website maintenance and support" ] ].freeze

  def up
    # The agency's services (docs/database-schema.md §3). The seven PRD services
    # start as empty drafts; Service.seed_defaults! covers schema loads.
    create_table :services, id: :uuid do |t|
      t.string :name, null: false
      t.string :slug, null: false
      t.string :summary, null: false, default: ""
      t.string :image_alt
      t.integer :position, null: false
      t.string :status, null: false, default: "draft"
      t.datetime :published_at
      t.string :seo_title
      t.string :seo_description
      t.timestamps
    end
    add_index :services, :slug, unique: true
    add_index :services, %i[ status position ]
    add_check_constraint :services, "status IN ('draft', 'published')", name: "services_status_check"

    PRD_SERVICES.each.with_index(1) do |(slug, name), position|
      execute <<~SQL
        INSERT INTO services (name, slug, position, created_at, updated_at)
        VALUES (#{quote(name)}, #{quote(slug)}, #{position}, now(), now())
      SQL
    end
  end

  def down
    drop_table :services
  end

  private
    def quote(value) = connection.quote(value)
end
