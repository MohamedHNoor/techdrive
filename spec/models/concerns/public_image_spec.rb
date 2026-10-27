require "rails_helper"

RSpec.describe PublicImage do
  def upload(name = "pixel.png", type = "image/png") = Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files", name), type)

  it "refuses a string, forged or a real signed id, without raising" do
    real = create(:media_asset).file.blob.signed_id

    [ "garbage", real ].each do |value|
      asset = build(:media_asset, file: nil)
      expect { asset.file = value }.not_to raise_error
      expect(asset).not_to be_valid
      expect(asset.errors[:file]).to eq([ "must be a PNG, JPEG, WebP or GIF image" ])
      expect(asset.file).not_to be_attached
    end
  end

  it "keeps the stored file when a string is assigned to a saved record" do
    asset = create(:media_asset)
    blob = asset.file.blob

    expect(asset.update(file: "garbage")).to be(false)
    expect(asset.reload.file.blob).to eq(blob)
  end

  it "accepts an upload after a refused string" do
    asset = build(:media_asset, file: nil)
    asset.file = "garbage"
    asset.file = upload

    expect(asset).to be_valid
  end

  it "leaves an optional image blank without errors" do
    expect(build(:service, image: nil)).to be_valid
  end
end
