class CreateClientOrganizations < ActiveRecord::Migration[8.1]
  def change
    create_table :client_organizations, id: :uuid do |t|
      t.string :name, null: false
      # Strings, not char(n), so db/schema.rb records them exactly; the check
      # constraints below fix the format (docs/database-schema.md §1).
      t.string :country, null: false
      t.string :default_currency, null: false
      t.string :status, null: false, default: "active"

      t.timestamps
    end
    add_index :client_organizations, "lower(name)", name: "index_client_organizations_on_lower_name"
    add_index :client_organizations, :status
    add_check_constraint :client_organizations, "country ~ '^[A-Z]{2}$'", name: "client_organizations_country_check"
    add_check_constraint :client_organizations, "default_currency IN ('NZD', 'USD')", name: "client_organizations_default_currency_check"
    add_check_constraint :client_organizations, "status IN ('active', 'inactive', 'archived')", name: "client_organizations_status_check"
  end
end
