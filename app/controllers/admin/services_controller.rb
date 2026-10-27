# The agency's services, managed by content managers and shown at /services.
class Admin::ServicesController < Admin::BaseController
  include ManagesContent

  before_action :set_service, only: %i[ edit update destroy ]

  def index
    @services = content_scope.with_attached_image.ordered
  end

  def new
    @service = Service.new
  end

  def create
    @service = Service.new(service_params)

    if @service.save
      redirect_to admin_services_path, notice: "Service added."
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit
    @stored_image = @service.image
  end

  # A refused replacement is never stored, so the page shows the saved image.
  def update
    attributes = service_params
    attributes = attributes.except(:image) if attributes[:image].blank?

    if @service.update(attributes)
      redirect_to admin_services_path, notice: "Service saved."
    else
      @stored_image = Service.find(@service.id).image
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    @service.destroy!
    redirect_to admin_services_path, notice: "Service deleted.", status: :see_other
  end

  private
    def content_model = Service

    def set_service
      @service = content_scope.find(params[:id])
    end

    def service_params
      params.expect(service: %i[ name slug summary description image image_alt remove_image seo_title seo_description ])
    end
end
