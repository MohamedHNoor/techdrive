class Public::PagesController < Public::BaseController
  # The home page is a fixed design (public/pages/home); its Page record only supplies SEO.
  def home
    @page = Page.published.find_by(slug: "home")
    @services = Service.published.ordered.to_a
  end

  # A legal page. The footer always links to all three, so one whose wording
  # isn't published yet answers with a short notice, not a 404.
  def show
    @page = Page.find_by(slug: params[:slug]) || Page.new(slug: params[:slug], title: Page::SYSTEM_PAGES.fetch(params[:slug]))
    return render :draft unless @page.published?

    load_sections
  end

  private
    def load_sections
      @sections = @page ? @page.page_sections.published.with_rich_text_body.includes(media_asset: { file_attachment: :blob }).to_a : []
      @services = @sections.any? { it.kind == "services" } ? Service.published.ordered.to_a : []
      # One FAQ section per page: a second would repeat the list and the FAQPage JSON-LD.
      faqs_section = @sections.find { it.kind == "faqs" }
      @faqs = faqs_section ? Faq.published.with_rich_text_answer.ordered.to_a : []
      @sections.select! do |section|
        case section.kind
        when "services" then @services.any?
        when "faqs" then @faqs.any? && section == faqs_section
        when "featured_portfolio", "testimonials" then false
        when "highlights", "process_steps", "reasons" then section.items.any?
        else section.heading.present? || section.body.present?
        end
      end
    end
end
