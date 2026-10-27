require "rails_helper"

RSpec.describe "Admin services", type: :request do
  include ActiveJob::TestHelper

  def html = Nokogiri::HTML(response.body)
  def upload(name = "pixel.png", type = "image/png") = Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files", name), type)

  let(:service_params) do
    { service: { name: "Business websites", slug: "", summary: "Sites that bring in enquiries.", description: "<p>We build it with you.</p>",
                 image: upload, image_alt: "A laptop showing a website", seo_title: "", seo_description: "" } }
  end

  { "the administrator" => :admin, "staff with the content permission" => :staff_content }.each do |who, actor|
    describe who do
      before { sign_in_as(world.public_send(actor)) }

      it "adds a service and sees it in the list" do
        get new_admin_service_path
        expect(response).to have_http_status(:ok)
        expect(html.at("input[type=file]#service_image")["accept"]).to eq("image/png,image/jpeg,image/webp,image/gif")

        expect { post admin_services_path, params: service_params }.to change(Service, :count).by(1)
        expect(response).to redirect_to(admin_services_path)
        expect(flash[:notice]).to eq("Service added.")
        service = Service.last
        expect(service).to have_attributes(slug: "business-websites", status: "draft", position: 1, image_alt: "A laptop showing a website")
        expect(service.description.to_plain_text).to eq("We build it with you.")

        get admin_services_path
        item = html.at("ol[aria-label='Services in order'] li")
        expect(item.text).to include("Business websites", "/services/business-websites", "Draft")
        expect(item.at("img")["alt"]).to eq("A laptop showing a website")
      end

      it "edits a service and keeps the image when none is chosen" do
        service = create(:service, :with_image)
        blob = service.image.blob

        get edit_admin_service_path(service)
        expect(response).to have_http_status(:ok)
        expect(html.at("img[alt='Current image']")).to be_present

        patch admin_service_path(service), params: { service: { name: "Renamed", slug: "renamed", image: "", seo_title: "Renamed | Nodeva" } }
        expect(response).to redirect_to(admin_services_path)
        expect(flash[:notice]).to eq("Service saved.")
        expect(service.reload).to have_attributes(name: "Renamed", slug: "renamed", seo_title: "Renamed | Nodeva")
        expect(service.image.blob).to eq(blob)
      end

      it "removes the image" do
        service = create(:service, :with_image)

        patch admin_service_path(service), params: { service: { remove_image: "1" } }
        expect(service.reload.image).not_to be_attached
        expect(service.image_alt).to be_nil
      end

      it "deletes a service and its image" do
        service = create(:service, :with_image)
        blob = service.image.blob

        perform_enqueued_jobs do
          expect { delete admin_service_path(service) }.to change(Service, :count).by(-1)
        end
        expect(response).to redirect_to(admin_services_path)
        expect(flash[:notice]).to eq("Service deleted.")
        expect(ActiveStorage::Blob.exists?(blob.id)).to be(false)
      end
    end
  end

  describe "with invalid input" do
    before { sign_in_as(world.admin) }

    it "shows the errors and stores nothing" do
      params = { service: { name: "", summary: "x", image: upload("not-an-image.png"), image_alt: "" } }

      expect { post admin_services_path, params: }.not_to change(ActiveStorage::Blob, :count)
      expect(response).to have_http_status(:unprocessable_content)
      expect(html.at("[role=alert]").text).to include("Name can't be blank", "Image must be a PNG, JPEG, WebP or GIF image")
      expect(Service.count).to eq(0)
    end

    it "refuses a taken address" do
      create(:service, slug: "branding")

      post admin_services_path, params: { service: { name: "Branding", slug: "branding" } }
      expect(response).to have_http_status(:unprocessable_content)
      expect(html.at("[role=alert]").text).to include("Slug has already been taken")
    end

    it "refuses a forged image string with the form errors" do
      post admin_services_path, params: { service: { name: "x", image: "garbage" } }
      expect(response).to have_http_status(:unprocessable_content)
      expect(html.at("[role=alert]").text).to include("Image must be a PNG, JPEG, WebP or GIF image")

      service = create(:service, :with_image)
      blob = service.image.blob
      patch admin_service_path(service), params: { service: { image: "garbage" } }
      expect(response).to have_http_status(:unprocessable_content)
      expect(service.reload.image.blob).to eq(blob)
    end

    it "keeps and shows the stored image when a replacement is refused" do
      service = create(:service, :with_image)
      blob = service.image.blob

      patch admin_service_path(service), params: { service: { image: upload("not-an-image.png") } }
      expect(response).to have_http_status(:unprocessable_content)
      expect(html.at("img[alt='Current image']")["src"]).to include(blob.key).or include(blob.signed_id)
      expect(service.reload.image.blob).to eq(blob)
    end

    it "gives 404 for an unknown service" do
      get edit_admin_service_path(SecureRandom.uuid)
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "publishing" do
    before { sign_in_as(world.admin) }

    it "refuses an empty seeded draft and says why" do
      Service.seed_defaults!
      service = Service.find_by!(slug: "business-websites")

      expect { post admin_service_publication_path(service) }.not_to change(AuditLog, :count)
      expect(response).to redirect_to(admin_services_path)
      expect(flash[:alert]).to eq("Can't publish yet: Summary can't be blank on a published service " \
                                  "and Description can't be blank on a published service.")
      expect(service.reload).to be_draft
    end
  end

  describe "ordering" do
    before { sign_in_as(world.admin) }

    it "moves services up and down" do
      first, second = create_list(:service, 2)

      patch admin_service_position_path(second), params: { direction: "up" }
      expect(response).to redirect_to(admin_services_path)
      expect(Service.ordered).to eq([ second, first ])

      patch admin_service_position_path(second), params: { direction: "down" }
      expect(Service.ordered).to eq([ first, second ])

      patch admin_service_position_path(first), params: { direction: "sideways" }
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "hides moves at the edges" do
      first, second = create_list(:service, 2)

      get admin_services_path
      expect(html.at("button[aria-label='Move #{first.name} up']")).to be_nil
      expect(html.at("button[aria-label='Move #{first.name} down']")).to be_present
      expect(html.at("button[aria-label='Move #{second.name} down']")).to be_nil
    end
  end

  describe "staff without the content permission" do
    it "are refused every action and change nothing" do
      service = create(:service)
      sign_in_as(world.staff_sam)

      get admin_services_path
      expect(response).to have_http_status(:forbidden)
      get new_admin_service_path
      expect(response).to have_http_status(:forbidden)
      expect { post admin_services_path, params: service_params }.not_to change(Service, :count)
      expect(response).to have_http_status(:forbidden)
      get edit_admin_service_path(service)
      expect(response).to have_http_status(:forbidden)
      patch admin_service_path(service), params: { service: { name: "Hacked" } }
      expect(response).to have_http_status(:forbidden)
      patch admin_service_position_path(service), params: { direction: "down" }
      expect(response).to have_http_status(:forbidden)
      expect { delete admin_service_path(service) }.not_to change(Service, :count)
      expect(response).to have_http_status(:forbidden)
      expect(service.reload.name).not_to eq("Hacked")
    end

    it "don't see Services in the sidebar" do
      sign_in_as(world.staff_sam)
      get admin_root_path

      expect(html.at("a[href='#{admin_services_path}']")).to be_nil
    end
  end

  it "shows Services in the sidebar to content managers" do
    sign_in_as(world.staff_content)
    get admin_services_path

    expect(html.at("a[href='#{admin_services_path}'][aria-current=page]")).to be_present
  end

  it "shows an empty state" do
    sign_in_as(world.admin)
    get admin_services_path

    expect(html.text).to include("No services yet")
    expect(html.at("a[href='#{new_admin_service_path}']")).to be_present
  end

  it "escapes names" do
    create(:service, name: "<script>alert(1)</script>")
    sign_in_as(world.admin)

    get admin_services_path
    expect(response.body).not_to include("<script>alert(1)</script>")
  end

  it "loads the list in a constant number of queries" do
    sign_in_as(world.admin)
    create(:service, :with_image)
    get admin_services_path

    count_queries = lambda do
      queries = 0
      callback = ->(*, payload) { queries += 1 unless payload[:name].in?(%w[ SCHEMA TRANSACTION ]) || payload[:cached] }
      ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { get admin_services_path }
      queries
    end

    baseline = count_queries.call
    create_list(:service, 3, :with_image)
    expect(count_queries.call).to eq(baseline)
  end
end
