require "rails_helper"

RSpec.describe "Admin media library", type: :request do
  include ActiveJob::TestHelper

  def html = Nokogiri::HTML(response.body)
  def upload(name = "pixel.png", type = "image/png") = Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files", name), type)

  let(:upload_params) { { media_asset: { title: "Team at work", alt_text: "Two people at a whiteboard", decorative: "0", file: upload } } }

  { "the administrator" => :admin, "staff with the content permission" => :staff_content }.each do |who, actor|
    describe who do
      before { sign_in_as(world.public_send(actor)) }

      it "uploads an image and sees it in the library" do
        get new_admin_media_asset_path
        expect(response).to have_http_status(:ok)
        expect(html.at("input[type=file]#media_asset_file")["accept"]).to eq("image/png,image/jpeg,image/webp,image/gif")

        expect { post admin_media_assets_path, params: upload_params }.to change(MediaAsset, :count).by(1)
        expect(response).to redirect_to(admin_media_assets_path)
        expect(flash[:notice]).to eq("Image uploaded.")
        asset = MediaAsset.last
        expect(asset).to have_attributes(title: "Team at work", uploaded_by: world.public_send(actor))

        get admin_media_assets_path
        image = html.at("ul[aria-label=Images] img")
        expect(image["alt"]).to eq("Two people at a whiteboard")
        expect(image["src"]).to be_present
        expect(response.body).to include(world.public_send(actor).name)
      end

      it "edits the details and keeps the file when no replacement is chosen" do
        asset = create(:media_asset)
        blob = asset.file.blob

        get edit_admin_media_asset_path(asset)
        expect(response).to have_http_status(:ok)

        patch admin_media_asset_path(asset), params: { media_asset: { title: "Renamed", alt_text: "", decorative: "1", file: "" } }
        expect(response).to redirect_to(admin_media_assets_path)
        expect(flash[:notice]).to eq("Image updated.")
        expect(asset.reload).to have_attributes(title: "Renamed", decorative: true, alt_text: nil)
        expect(asset.file.blob).to eq(blob)
      end

      it "replaces the file" do
        asset = create(:media_asset)

        patch admin_media_asset_path(asset), params: { media_asset: { file: upload("pixel.gif", "image/gif") } }
        expect(response).to redirect_to(admin_media_assets_path)
        expect(asset.reload.file.blob.content_type).to eq("image/gif")
      end

      it "keeps and shows the stored image when a replacement is refused" do
        asset = create(:media_asset)
        blob = asset.file.blob

        patch admin_media_asset_path(asset), params: { media_asset: { file: upload("not-an-image.png") } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(html.at("[role=alert]").text).to include("File must be a PNG, JPEG, WebP or GIF image")
        expect(html.at("img[alt='Current image']")["src"]).to include(blob.key).or include(blob.signed_id)
        expect(asset.reload.file.blob).to eq(blob)
      end

      it "deletes an image and its file" do
        asset = create(:media_asset)
        blob = asset.file.blob

        perform_enqueued_jobs do
          expect { delete admin_media_asset_path(asset) }.to change(MediaAsset, :count).by(-1)
        end
        expect(response).to redirect_to(admin_media_assets_path)
        expect(flash[:notice]).to eq("Image deleted.")
        expect(ActiveStorage::Blob.exists?(blob.id)).to be(false)
      end
    end
  end

  describe "with an invalid upload" do
    before { sign_in_as(world.admin) }

    it "shows errors and stores nothing" do
      params = { media_asset: { title: "", alt_text: "", decorative: "0", file: upload("drawing.svg", "image/svg+xml") } }

      expect { post admin_media_assets_path, params: params }.not_to change(ActiveStorage::Blob, :count)
      expect(response).to have_http_status(:unprocessable_content)
      expect(html.at("[role=alert]").text).to include("Title can't be blank", "Alt text can't be blank unless the image is decorative",
                                                      "File must be a PNG, JPEG, WebP or GIF image")
      expect(MediaAsset.count).to eq(0)
    end

    it "requires a file" do
      post admin_media_assets_path, params: { media_asset: { title: "x", alt_text: "y" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(html.at("[role=alert]").text).to include("File must be chosen")
    end

    it "refuses another image's signed id in place of a file" do
      other = create(:media_asset)

      post admin_media_assets_path, params: { media_asset: { title: "Copy", alt_text: "Copy", file: other.file.blob.signed_id } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(other.file.blob.attachments.count).to eq(1)
    end

    it "refuses a forged string in place of a file with the form errors" do
      expect { post admin_media_assets_path, params: { media_asset: { title: "x", alt_text: "y", file: "garbage" } } }
        .not_to change(ActiveStorage::Blob, :count)
      expect(response).to have_http_status(:unprocessable_content)
      expect(html.at("[role=alert]").text).to include("File must be a PNG, JPEG, WebP or GIF image")
      expect(MediaAsset.count).to eq(0)

      asset = create(:media_asset)
      blob = asset.file.blob
      patch admin_media_asset_path(asset), params: { media_asset: { file: "garbage" } }
      expect(response).to have_http_status(:unprocessable_content)
      expect(html.at("[role=alert]").text).to include("File must be a PNG, JPEG, WebP or GIF image")
      expect(asset.reload.file.blob).to eq(blob)
    end

    it "gives 404 for an unknown image" do
      get edit_admin_media_asset_path(SecureRandom.uuid)
      expect(response).to have_http_status(:not_found)
    end
  end

  it "refuses to delete an image that a section uses" do
    sign_in_as(world.admin)
    asset = create(:media_asset)
    create(:page_section, kind: "hero", heading: "Hero", media_asset: asset)

    expect { delete admin_media_asset_path(asset) }.not_to change(MediaAsset, :count)
    expect(response).to redirect_to(admin_media_assets_path)
    expect(flash[:alert]).to eq("This image is used by 1 section. Choose another image there first.")
    expect(asset.reload.file).to be_attached
  end

  it "refuses cleanly when a section picks the image during the delete" do
    sign_in_as(world.admin)
    asset = create(:media_asset)
    allow(PageSection).to receive(:where).and_call_original
    allow(PageSection).to receive(:where).with(media_asset: asset).and_return(PageSection.none, PageSection.where(id: nil))
    allow_any_instance_of(MediaAsset).to receive(:destroy!).and_raise(ActiveRecord::InvalidForeignKey)

    delete admin_media_asset_path(asset)
    expect(response).to redirect_to(admin_media_assets_path)
    expect(flash[:alert]).to start_with("This image is used by")
  end

  describe "staff without the content permission" do
    it "are refused every action and change nothing" do
      asset = create(:media_asset)
      sign_in_as(world.staff_sam)

      get admin_media_assets_path
      expect(response).to have_http_status(:forbidden)
      get new_admin_media_asset_path
      expect(response).to have_http_status(:forbidden)
      expect { post admin_media_assets_path, params: upload_params }.not_to change(MediaAsset, :count)
      expect(response).to have_http_status(:forbidden)
      get edit_admin_media_asset_path(asset)
      expect(response).to have_http_status(:forbidden)
      patch admin_media_asset_path(asset), params: { media_asset: { title: "Hacked" } }
      expect(response).to have_http_status(:forbidden)
      expect { delete admin_media_asset_path(asset) }.not_to change(MediaAsset, :count)
      expect(response).to have_http_status(:forbidden)
      expect(asset.reload.title).not_to eq("Hacked")
    end
  end

  it "sends signed-out visitors to sign in" do
    get admin_media_assets_path
    expect(response).to redirect_to(login_path)
  end

  it "shows an empty state" do
    sign_in_as(world.admin)
    get admin_media_assets_path

    expect(html.text).to include("No images yet")
    expect(html.at("a[href='#{new_admin_media_asset_path}']")).to be_present
  end

  it "escapes titles and alt text" do
    create(:media_asset, title: "<script>alert(1)</script>", alt_text: %("><img src=x onerror=alert(1)>))
    sign_in_as(world.admin)

    get admin_media_assets_path

    expect(response.body).not_to include("<script>alert(1)</script>")
    expect(html.css("img[onerror]")).to be_empty
  end

  it "loads the library in a constant number of queries" do
    sign_in_as(world.admin)
    # Uploaded by someone other than the signed-in user, whose row is already cached.
    create(:media_asset, uploaded_by: world.staff_content)
    get admin_media_assets_path

    count_queries = lambda do
      queries = 0
      callback = ->(*, payload) { queries += 1 unless payload[:name].in?(%w[ SCHEMA TRANSACTION ]) || payload[:cached] }
      ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { get admin_media_assets_path }
      queries
    end

    baseline = count_queries.call
    create_list(:media_asset, 4, uploaded_by: world.staff_content)
    expect(count_queries.call).to eq(baseline)
  end
end
