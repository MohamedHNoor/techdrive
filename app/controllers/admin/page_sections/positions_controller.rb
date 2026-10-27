class Admin::PageSections::PositionsController < Admin::BaseController
  include ManagesContent, MovesContent

  private
    def content_model = PageSection
    def content_record = @section ||= find_page.page_sections.find(params[:section_id])
    def content_return_path = edit_admin_page_path(content_record.page_id, anchor: "sections")
end
