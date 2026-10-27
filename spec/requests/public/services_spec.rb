require "rails_helper"

RSpec.describe "Public services", type: :request do
  def html = Nokogiri::HTML(response.body)

  describe "GET /services" do
    it "lists published services in display order, without drafts" do
      second = create(:service, name: "API integrations", status: "published")
      create(:service, name: "Secret draft")
      first = create(:service, :with_image, name: "Business websites", status: "published")
      2.times { first.move_higher! }

      get services_path

      expect(response).to have_http_status(:ok)
      cards = html.css("ul[aria-label=Services] li")
      expect(cards.map { it.at("h2").text }).to eq([ first.name, second.name ])
      expect(html.text).not_to include("Secret draft")
      expect(cards.first.at("img")["alt"]).to eq("A laptop showing a website")
      expect(cards.first.at("img")["loading"]).to eq("lazy")
      expect(cards.first.at("a")["href"]).to eq("/services/business-websites")
      expect(html.at("title").text).to eq("Services · Nodeva Digital")
    end

    it "uses the site's default search description" do
      SiteSetting.instance.update!(default_seo_description: "A New Zealand web agency.")

      get services_path
      expect(html.at("meta[name=description]")["content"]).to eq("A New Zealand web agency.")
    end

    it "says when nothing is published yet" do
      create(:service)

      get services_path
      expect(html.text).to include("Our services will be listed here soon.")
      expect(html.at("ul[aria-label=Services]")).to be_nil
    end
  end

  describe "GET /services/:slug" do
    it "shows a published service with its search title and description" do
      create(:service, :with_image, name: "SaaS development", status: "published",
                                    seo_title: "SaaS development in NZ", seo_description: "Products built to scale.")

      get service_path("saas-development")

      expect(response).to have_http_status(:ok)
      expect(html.at("h1").text).to eq("SaaS development")
      expect(html.at("title").text).to eq("SaaS development in NZ")
      expect(html.at("meta[name=description]")["content"]).to eq("Products built to scale.")
      expect(html.at(".rich-text").text).to include("We plan, design and build the site with you.")
      expect(html.at("main img")["alt"]).to eq("A laptop showing a website")
      expect(html.at("a[href='/services']").text).to eq("All services")
      expect(html.at("a[href='/contact']").text).to eq("Start a project")
    end

    it "falls back to the name and summary" do
      create(:service, name: "API integrations", summary: "Connect your tools.", status: "published")

      get service_path("api-integrations")
      expect(html.at("title").text).to eq("API integrations · Nodeva Digital")
      expect(html.at("meta[name=description]")["content"]).to eq("Connect your tools.")
    end

    it "is 404 for a draft or an unknown slug" do
      create(:service, name: "Draft service")

      get service_path("draft-service")
      expect(response).to have_http_status(:not_found)
      get service_path("no-such-service")
      expect(response).to have_http_status(:not_found)
    end

    it "renders stored hostile markup sanitized and escapes plain fields" do
      service = create(:service, name: "<script>alert(1)</script>", slug: "hostile", status: "published")
      service.description.update_column(:body, %(<p onclick="alert(1)">Hi</p><script>alert(2)</script><a href="javascript:alert(3)">x</a>))

      get service_path("hostile")
      expect(response.body).not_to include("<script>alert", "onclick", "javascript:alert")
      expect(html.at("h1").text).to eq("<script>alert(1)</script>")
    end
  end
end
