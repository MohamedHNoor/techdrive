class Admin::Services::PositionsController < Admin::BaseController
  include ManagesContent, MovesContent

  private
    def content_model = Service
    def content_record = @service ||= content_scope.find(params[:service_id])
    def content_return_path = admin_services_path
end
