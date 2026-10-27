# The media library: images for public content, managed by the administrator
# and staff with can_manage_content.
class Admin::MediaAssetsController < Admin::BaseController
  # Checked before any lookup, so staff without the permission always get 403.
  before_action { authorize MediaAsset, policy_class: Admin::ContentPolicy }
  before_action :set_media_asset, only: %i[ edit update destroy ]

  def index
    @media_assets = scoped_assets.with_attached_file.preload(:uploaded_by).newest_first
  end

  def new
    @media_asset = MediaAsset.new
  end

  def create
    @media_asset = MediaAsset.new(media_asset_params.merge(uploaded_by: Current.user))

    if @media_asset.save
      redirect_to admin_media_assets_path, notice: "Image uploaded."
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit
    @stored_file = @media_asset.file
  end

  # A refused replacement is never stored, so the page shows the saved image.
  def update
    attributes = media_asset_params
    attributes = attributes.except(:file) if attributes[:file].blank?

    if @media_asset.update(attributes)
      redirect_to admin_media_assets_path, notice: "Image updated."
    else
      @stored_file = MediaAsset.find(@media_asset.id).file
      render :edit, status: :unprocessable_content
    end
  end

  # Sections hold the image with a RESTRICT foreign key; the rescue covers a
  # section picking it between the check and the delete.
  def destroy
    if (uses = PageSection.where(media_asset: @media_asset).count).positive?
      return refuse_destroy(uses)
    end

    @media_asset.destroy!
    redirect_to admin_media_assets_path, notice: "Image deleted.", status: :see_other
  rescue ActiveRecord::InvalidForeignKey
    refuse_destroy(PageSection.where(media_asset: @media_asset).count)
  end

  private
    def refuse_destroy(uses)
      redirect_to admin_media_assets_path, status: :see_other,
        alert: "This image is used by #{helpers.pluralize(uses, "section")}. Choose another image there first."
    end

    def scoped_assets = policy_scope(MediaAsset, policy_scope_class: Admin::ContentPolicy::Scope)

    def set_media_asset
      @media_asset = scoped_assets.find(params[:id])
    end

    def media_asset_params
      params.expect(media_asset: %i[ title alt_text decorative file ])
    end
end
