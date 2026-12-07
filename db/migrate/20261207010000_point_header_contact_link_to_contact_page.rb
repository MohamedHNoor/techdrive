# The header's Contact link pointed at the home page's closing section
# (/#contact) until the enquiry form arrived at /contact (feature 16a). This
# moves header links whose URL is exactly /#contact there, published or draft;
# every other link, including one the agency has pointed elsewhere, is left
# alone. Rolling back moves them back.
class PointHeaderContactLinkToContactPage < ActiveRecord::Migration[8.1]
  def up
    execute "UPDATE navigation_links SET url = '/contact', updated_at = NOW() WHERE location = 'header' AND url = '/#contact'"
  end

  def down
    execute "UPDATE navigation_links SET url = '/#contact', updated_at = NOW() WHERE location = 'header' AND url = '/contact'"
  end
end
