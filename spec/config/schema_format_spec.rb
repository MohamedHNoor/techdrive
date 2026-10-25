require "rails_helper"

# db/schema.rb cannot record PostgreSQL char(n), so a database built from it
# would differ from a migrated one. Code columns are strings with a check
# constraint instead (docs/database-schema.md §1).
RSpec.describe "Schema format" do
  it "uses no char(n) columns in migrations" do
    offenders = Rails.root.glob("db/migrate/*.rb").select { it.read.match?(/["']char\(\d+\)["']|:char\b/) }

    expect(offenders.map(&:basename).map(&:to_s)).to be_empty
  end

  it "has no fixed-length char columns in the database" do
    char_columns = ActiveRecord::Base.connection.select_values(<<~SQL)
      SELECT table_name || '.' || column_name FROM information_schema.columns
      WHERE table_schema = 'public' AND data_type = 'character'
    SQL

    expect(char_columns).to be_empty
  end
end
