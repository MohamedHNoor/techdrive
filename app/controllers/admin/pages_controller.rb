# The public site's fixed pages: content managers edit the title and SEO fields
# here, and the page's sections on the same screen.
class Admin::PagesController < Admin::BaseController
  include ManagesContent

  def index
    @pages = content_scope.in_site_order
    @section_counts = PageSection.where(page: @pages).group(:page_id).count
  end

  def edit
    @page = find_page(params[:id])
  end

  def update
    @page = find_page(params[:id])

    if @page.update(params.expect(page: %i[ title seo_title seo_description ]))
      redirect_to edit_admin_page_path(@page), notice: "Page saved."
    else
      render :edit, status: :unprocessable_content
    end
  end

  private
    def content_model = Page
end
