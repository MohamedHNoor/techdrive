class Admin::NavigationLinks::PositionsController < Admin::BaseController
  include ManagesContent, MovesContent

  private
    def content_model = NavigationLink
    def content_record = @navigation_link ||= content_scope.find(params[:navigation_link_id])
    def content_return_path = admin_navigation_links_path(anchor: content_record.location)
end
