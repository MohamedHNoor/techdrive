class Admin::Pages::PublicationsController < Admin::BaseController
  include ManagesContent, PublishesContent

  private
    def content_model = Page
    def content_record = @page ||= find_page
    def content_return_path = edit_admin_page_path(content_record)
end
