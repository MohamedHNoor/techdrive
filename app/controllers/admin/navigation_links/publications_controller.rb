class Admin::NavigationLinks::PublicationsController < Admin::BaseController
  include ManagesContent, PublishesContent

  private
    def content_model = NavigationLink
    def content_record = @navigation_link ||= content_scope.find(params[:navigation_link_id])
    def content_return_path = admin_navigation_links_path
end
