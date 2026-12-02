# Frequently asked questions, managed by content managers and shown by the FAQ
# page section once published.
class Admin::FaqsController < Admin::BaseController
  include ManagesContent

  before_action :set_faq, only: %i[ edit update destroy ]

  def index
    @faqs = content_scope.ordered
  end

  def new
    @faq = Faq.new
  end

  def create
    @faq = Faq.new(faq_params)

    if @faq.save
      redirect_to admin_faqs_path, notice: "Question added."
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit
  end

  def update
    if @faq.update(faq_params)
      redirect_to admin_faqs_path, notice: "Question saved."
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    @faq.destroy!
    redirect_to admin_faqs_path, notice: "Question deleted.", status: :see_other
  end

  private
    def content_model = Faq

    def set_faq
      @faq = content_scope.find(params[:id])
    end

    def faq_params
      params.expect(faq: %i[ question answer ])
    end
end
