# The footer links to the terms, privacy and cookie pages (owner decision,
# 2026-12-07). This adds the Cookie Policy page as a draft, and renames the
# terms page "Terms of Service" where it still has its original title. Rolling
# back reverses both, but keeps a cookie page that was published or given
# sections.
class AddCookiePolicyPage < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      INSERT INTO pages (slug, title, status, system, created_at, updated_at)
      VALUES ('cookies', 'Cookie Policy', 'draft', true, now(), now())
      ON CONFLICT (slug) DO NOTHING
    SQL
    execute "UPDATE pages SET title = 'Terms of Service', updated_at = now() WHERE slug = 'terms' AND title = 'Terms and Conditions'"
  end

  def down
    execute "UPDATE pages SET title = 'Terms and Conditions', updated_at = now() WHERE slug = 'terms' AND title = 'Terms of Service'"
    execute <<~SQL
      DELETE FROM pages
      WHERE slug = 'cookies' AND status = 'draft'
        AND NOT EXISTS (SELECT 1 FROM page_sections WHERE page_sections.page_id = pages.id)
    SQL
  end
end
