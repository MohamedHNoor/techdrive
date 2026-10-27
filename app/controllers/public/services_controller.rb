# The agency's published services. Drafts and unknown slugs are 404s.
class Public::ServicesController < Public::BaseController
  def index
    @services = Service.published.with_attached_image.ordered
  end

  def show
    @service = Service.published.with_attached_image.find_by!(slug: params[:slug])
  end
end
