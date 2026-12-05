# The public site became the home page plus the legal pages on 2026-12-05, and
# its header now links to the home page's sections. This deletes the header
# links of the old design: Home ("/") and any link to the removed pages
# (services, about, process, pricing, contact). When that leaves the header
# empty, it adds the design's four links. Links to anything else are kept.
# Rolling back does not restore the deleted rows.
class ReplaceOldHeaderLinks < ActiveRecord::Migration[8.1]
  OLD_LINKS = "url = '/' OR url ~ '^/(services|about|process|pricing|contact)([/?#].*)?$'".freeze
  DESIGN_LINKS = [ [ "How we work", "/#how" ], [ "Services", "/#services" ], [ "Client portal", "/#portal" ], [ "Contact", "/#contact" ] ].freeze

  def up
    execute "DELETE FROM navigation_links WHERE location = 'header' AND (#{OLD_LINKS})"
    return if select_value("SELECT 1 FROM navigation_links WHERE location = 'header' LIMIT 1")

    DESIGN_LINKS.each.with_index(1) do |(label, url), position|
      execute <<~SQL
        INSERT INTO navigation_links (location, label, url, position, status, created_at, updated_at)
        VALUES ('header', #{quote(label)}, #{quote(url)}, #{position}, 'published', NOW(), NOW())
      SQL
    end
  end

  def down
    # The deleted links pointed at pages that no longer exist, so there is nothing to restore.
  end
end
