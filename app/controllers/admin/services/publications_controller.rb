class Admin::Services::PublicationsController < Admin::BaseController
  include ManagesContent, PublishesContent

  private
    def content_model = Service
    def content_record = @service ||= content_scope.find(params[:service_id])
    def content_return_path = admin_services_path
end
