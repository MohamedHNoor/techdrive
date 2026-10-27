# A page's sections. The kind is chosen when a section is added and never
# changes; the form and the permitted params follow PageSection::KINDS.
class Admin::PageSectionsController < Admin::BaseController
  include ManagesContent

  before_action { @page = find_page }
  before_action :set_section, only: %i[ edit update destroy ]

  def new
    @section = @page.page_sections.build(kind: requested_kind)
  end

  def create
    @section = @page.page_sections.build(kind: requested_kind)
    @section.assign_attributes(section_params)

    if @section.save
      redirect_to edit_admin_page_path(@page, anchor: "sections"), notice: "Section added."
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit
  end

  def update
    if @section.update(section_params)
      redirect_to edit_admin_page_path(@page, anchor: "sections"), notice: "Section saved."
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    @section.destroy!
    redirect_to edit_admin_page_path(@page, anchor: "sections"), notice: "Section deleted.", status: :see_other
  end

  private
    def content_model = PageSection

    def set_section
      @section = @page.page_sections.find(params[:id])
    end

    def requested_kind
      PageSection::KINDS.key?(params[:kind].to_s) ? params[:kind].to_s : raise(ActiveRecord::RecordNotFound)
    end

    # Only the fields this kind uses; anything else in the request is ignored.
    def section_params
      fields = PageSection::KINDS.fetch(@section.kind)
      permitted = []
      permitted << :heading if fields.include?(:heading)
      permitted << :subheading if fields.include?(:subheading)
      permitted += %i[ cta_label cta_url ] if fields.include?(:cta)
      permitted += %i[ secondary_cta_label secondary_cta_url ] if fields.include?(:secondary_cta)
      permitted << :media_asset_id if fields.include?(:media_asset)
      permitted << :body if fields.include?(:body)
      permitted << { item_rows: %i[ title description ] } if fields.include?(:items)
      params.fetch(:page_section, {}).permit(*permitted)
    end
end
