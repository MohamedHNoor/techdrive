class Public::PagesController < Public::BaseController
  def home
    @page = Page.published.find_by(slug: "home")
    load_sections
  end

  def show
    @page = Page.published.find_by!(slug: params[:slug])
    load_sections
  end

  private
    def load_sections
      @sections = @page ? @page.page_sections.published.with_rich_text_body.includes(media_asset: { file_attachment: :blob }).to_a : []
      @services = @sections.any? { it.kind == "services" } ? Service.published.with_attached_image.ordered.to_a : []
      @sections.select! do |section|
        case section.kind
        when "services" then @services.any?
        when "featured_portfolio", "testimonials", "faqs" then false
        when "highlights", "process_steps", "reasons" then section.items.any?
        else section.heading.present? || section.body.present?
        end
      end
      @hero_section = @sections.find { it.kind == "hero" } if action_name == "home"
    end
end
