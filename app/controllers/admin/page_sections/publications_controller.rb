class Admin::PageSections::PublicationsController < Admin::BaseController
  include ManagesContent, PublishesContent

  private
    def content_model = PageSection
    def content_record = @section ||= find_page.page_sections.find(params[:section_id])
    def content_return_path = edit_admin_page_path(content_record.page_id)
end
