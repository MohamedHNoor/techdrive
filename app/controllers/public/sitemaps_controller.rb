# The XML sitemap: exactly the public pages the site serves. The home page and
# the enquiry form are fixed designs that render without a Page record, so they
# are always listed (the form's thank-you page is not); the legal pages answer
# 404 as drafts, so only published ones are.
class Public::SitemapsController < Public::BaseController
  def show
    legal_slugs = Page.published.where(slug: Page::SYSTEM_PAGES.keys - [ "home" ]).in_site_order.pluck(:slug)
    @urls = [ root_url, contact_url, *legal_slugs.map { public_page_url(it) } ]
  end
end
