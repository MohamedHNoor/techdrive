class Admin::Faqs::PositionsController < Admin::BaseController
  include ManagesContent, MovesContent

  private
    def content_model = Faq
    def content_record = @faq ||= content_scope.find(params[:faq_id])
    def content_return_path = admin_faqs_path
end
