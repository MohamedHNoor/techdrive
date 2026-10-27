require "rails_helper"

RSpec.describe MediaAsset do
  include ActiveJob::TestHelper

  def upload(name, type = "image/png") = Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files", name), type)

  it "stores an image on the public service" do
    asset = create(:media_asset)

    expect(asset.file.blob.service_name).to eq("local_public")
    expect(asset.file.blob.content_type).to eq("image/png")
  end

  it "accepts the allowed image types" do
    expect(build(:media_asset, file: upload("pixel.gif", "image/gif"))).to be_valid
  end

  it "requires a title and a file" do
    asset = build(:media_asset, title: "  ", file: nil)

    expect(asset).not_to be_valid
    expect(asset.errors[:title]).to include("can't be blank")
    expect(asset.errors[:file]).to include("must be chosen")
  end

  it "judges the type by the file's bytes, not its name or claimed type" do
    asset = build(:media_asset, file: upload("not-an-image.png", "image/png"))

    expect(asset).not_to be_valid
    expect(asset.errors[:file]).to include("must be a PNG, JPEG, WebP or GIF image")
  end

  it "refuses an existing blob or signed id instead of an uploaded file" do
    other = create(:media_asset)

    [ other.file.blob, other.file.blob.signed_id ].each do |attachable|
      asset = build(:media_asset, file: attachable)
      expect(asset).not_to be_valid
      expect(asset.errors[:file]).to include("must be a PNG, JPEG, WebP or GIF image")
    end
  end

  it "keeps a stored image valid when other fields change" do
    asset = create(:media_asset)

    expect(MediaAsset.find(asset.id).update(title: "Renamed")).to be(true)
  end

  it "refuses SVG images" do
    asset = build(:media_asset, file: upload("drawing.svg", "image/svg+xml"))

    expect(asset).not_to be_valid
    expect(asset.errors[:file]).to include("must be a PNG, JPEG, WebP or GIF image")
  end

  it "refuses files over 10 MB" do
    asset = build(:media_asset)
    asset.file.blob.byte_size = 10.megabytes + 1

    expect(asset).not_to be_valid
    expect(asset.errors[:file]).to include("must be 10 MB or smaller")
  end

  it "requires alt text unless the image is decorative" do
    asset = build(:media_asset, alt_text: " ")

    expect(asset).not_to be_valid
    expect(asset.errors[:alt_text]).to include("can't be blank unless the image is decorative")
    expect(build(:media_asset, :decorative)).to be_valid
  end

  it "clears alt text on a decorative image" do
    asset = create(:media_asset, decorative: true, alt_text: "Leftover text")

    expect(asset.reload.alt_text).to be_nil
  end

  it "limits the alt text to 250 characters" do
    asset = build(:media_asset, alt_text: "a" * 251)

    expect(asset).not_to be_valid
    expect(asset.errors[:alt_text]).to include("is too long (maximum is 250 characters)")
  end

  it "purges the file when deleted" do
    asset = create(:media_asset)
    blob = asset.file.blob

    perform_enqueued_jobs { asset.destroy! }
    expect(ActiveStorage::Blob.exists?(blob.id)).to be(false)
  end
end
