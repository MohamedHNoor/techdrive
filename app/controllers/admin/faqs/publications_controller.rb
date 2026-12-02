class Admin::Faqs::PublicationsController < Admin::BaseController
  include ManagesContent, PublishesContent

  private
    def content_model = Faq
    def content_record = @faq ||= content_scope.find(params[:faq_id])
    def content_return_path = admin_faqs_path
end
