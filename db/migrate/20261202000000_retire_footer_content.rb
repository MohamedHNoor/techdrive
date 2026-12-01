# The public footer became a slim bar on 2026-12-02: no tagline, footer text or
# footer navigation. This removes that stored content and limits navigation
# links to the header. Rolling back restores the columns and the footer
# location, but not the deleted values or rows.
class RetireFooterContent < ActiveRecord::Migration[8.1]
  def up
    execute "DELETE FROM navigation_links WHERE location = 'footer'"
    remove_check_constraint :navigation_links, name: "navigation_links_location_check"
    add_check_constraint :navigation_links, "location IN ('header')", name: "navigation_links_location_check"

    remove_column :site_settings, :tagline
    remove_column :site_settings, :footer_text
  end

  def down
    add_column :site_settings, :tagline, :string
    add_column :site_settings, :footer_text, :text

    remove_check_constraint :navigation_links, name: "navigation_links_location_check"
    add_check_constraint :navigation_links, "location IN ('header', 'footer')", name: "navigation_links_location_check"
  end
end
