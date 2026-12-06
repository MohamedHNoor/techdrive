# robots.txt lets every crawler in and announces the sitemap. It is served here
# rather than from public/ because the Sitemap line needs the absolute URL,
# which depends on the host.
class Public::RobotsController < Public::BaseController
  def show
  end
end
