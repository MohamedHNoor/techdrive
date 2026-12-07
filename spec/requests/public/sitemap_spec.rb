require "rails_helper"

RSpec.describe "Sitemap", type: :request do
  def sitemap = Nokogiri::XML(response.body)
  def locs = sitemap.xpath("/sm:urlset/sm:url/sm:loc", "sm" => "http://www.sitemaps.org/schemas/sitemap/0.9").map(&:text)

  it "lists the home page and the enquiry form for signed-out visitors as an XML sitemap, even without a home page record" do
    get sitemap_path

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("application/xml")
    expect(response.body).to start_with("<?xml")
    expect(sitemap.root.name).to eq("urlset")
    expect(sitemap.root.namespace.href).to eq("http://www.sitemaps.org/schemas/sitemap/0.9")
    expect(locs).to eq([ "http://www.example.com/", "http://www.example.com/contact" ])
    expect(locs).not_to include("http://www.example.com/contact/thanks")
  end

  it "lists the published legal pages in site order with absolute URLs on the request host" do
    create(:page, slug: "home", status: "draft")
    create(:page, slug: "cookies", status: "published")
    create(:page, slug: "terms", status: "published")
    create(:page, slug: "privacy", status: "published")

    host! "techdrive.example"
    get sitemap_path

    expect(locs).to eq([ "http://techdrive.example/", "http://techdrive.example/contact", "http://techdrive.example/privacy",
                         "http://techdrive.example/terms", "http://techdrive.example/cookies" ])
  end

  it "leaves out draft legal pages and the rows left from removed pages" do
    create(:page, slug: "privacy", status: "published")
    create(:page, slug: "terms", status: "draft")
    %w[ about process pricing contact ].each { create(:page, slug: it, title: it.capitalize, status: "published") }

    get sitemap_path

    expect(locs).to eq([ "http://www.example.com/", "http://www.example.com/contact", "http://www.example.com/privacy" ])
  end

  it "answers only at /sitemap.xml" do
    [ "/sitemap", "/sitemap.xml.xml", "/sitemap.json" ].each do |path|
      get path
      expect(response).to have_http_status(:not_found), path
    end
  end
end
