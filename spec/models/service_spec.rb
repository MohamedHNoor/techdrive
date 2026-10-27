require "rails_helper"

RSpec.describe Service do
  include ActiveJob::TestHelper

  def errors_on(record, attribute) = record.tap(&:validate).errors[attribute]
  def upload(name = "pixel.png", type = "image/png") = Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files", name), type)

  it "generates the slug from the name and appends in display order" do
    first = create(:service, name: "Business websites")
    second = create(:service, name: "API integrations")

    expect(first.slug).to eq("business-websites")
    expect([ first.position, second.position ]).to eq([ 1, 2 ])
    expect(Service.ordered).to eq([ first, second ])
  end

  it "requires a name of at most 80 characters" do
    expect(build(:service, name: " ")).not_to be_valid
    expect(errors_on(build(:service, name: "a" * 81), :name)).to include("is too long (maximum is 80 characters)")
  end

  it "keeps a summary of at most 200 characters" do
    expect(errors_on(build(:service, summary: "a" * 201), :summary)).to include("is too long (maximum is 200 characters)")
  end

  it "lets a draft have no summary or description" do
    expect(build(:service, summary: "", description: nil)).to be_valid
  end

  it "requires a summary and description to publish" do
    service = create(:service, summary: "", description: nil)

    expect { service.publish! }.to raise_error(ActiveRecord::RecordInvalid)
    expect(service.errors[:summary]).to include("can't be blank on a published service")
    expect(service.errors[:description]).to include("can't be blank on a published service")
    expect(service.reload).to be_draft
  end

  it "keeps a published service from being emptied" do
    service = create(:service, status: "published")

    expect(service.update(summary: " ")).to be(false)
  end

  it "requires alt text with an image and clears it without one" do
    expect(errors_on(build(:service, :with_image, image_alt: " "), :image_alt)).to include("can't be blank when there is an image")
    expect(create(:service, image_alt: "Left over").image_alt).to be_nil
  end

  it "stores the image on the public service and checks its bytes" do
    expect(create(:service, :with_image).image.blob.service_name).to eq("local_public")
    expect(errors_on(build(:service, :with_image, image: upload("not-an-image.png")), :image))
      .to include("must be a PNG, JPEG, WebP or GIF image")
  end

  it "removes the image and its alt text on request" do
    service = create(:service, :with_image)

    service.update!(remove_image: true)
    expect(service.reload.image).not_to be_attached
    expect(service.image_alt).to be_nil
  end

  it "keeps a new image chosen together with remove" do
    service = create(:service, :with_image)

    service.update!(remove_image: true, image: upload("pixel.gif", "image/gif"))
    expect(service.reload.image.blob.content_type).to eq("image/gif")
  end

  it "refuses attachments and images in the description" do
    expect(errors_on(build(:service, description: %(<p>Hi</p><img src="https://tracker.example/p.png">)), :description))
      .to include("can't contain images; use the media library")
  end

  it "limits the SEO fields" do
    service = build(:service, seo_title: "a" * 71, seo_description: "a" * 161)

    expect(errors_on(service, :seo_title)).to include("is too long (maximum is 70 characters)")
    expect(errors_on(service, :seo_description)).to include("is too long (maximum is 160 characters)")
  end

  it "purges the image when deleted" do
    service = create(:service, :with_image)
    blob = service.image.blob

    perform_enqueued_jobs { service.destroy! }
    expect(ActiveStorage::Blob.exists?(blob.id)).to be(false)
  end

  describe ".seed_defaults!" do
    it "adds the seven PRD services as drafts in order" do
      Service.seed_defaults!

      expect(Service.ordered.pluck(:slug)).to eq(%w[ business-websites custom-web-applications saas-development e-commerce-development
                                                    client-portals-and-dashboards api-integrations website-maintenance-and-support ])
      expect(Service.published).to be_empty
      expect(Service.all).to all(be_valid)
    end

    it "does nothing once any service exists" do
      create(:service)

      expect { Service.seed_defaults! }.not_to change(Service, :count)
    end
  end
end
