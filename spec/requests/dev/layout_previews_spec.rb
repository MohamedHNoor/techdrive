require "rails_helper"

RSpec.describe "Dev layout previews", type: :request do
  def html
    Nokogiri::HTML(response.body)
  end

  it "previews the public layout" do
    get dev_layout_preview_path("public")

    expect(response).to have_http_status(:ok)
    expect(html.at("html")["data-theme"]).to eq("nodeva-dark")
  end

  it "returns not found for an unknown layout" do
    get "/dev/layouts/nope"

    expect(response).to have_http_status(:not_found)
  end

  describe "auth layout" do
    it "starts light with a skip link, main landmark, home logo and no navigation" do
      get dev_layout_preview_path("auth")

      expect(html.at("html")["data-theme"]).to eq("nodeva-light")
      expect(html.at("body a")["href"]).to eq("#main")
      expect(html.at("main#main")).to be_present
      expect(html.at('a[aria-label="Nodeva Digital home"]')["href"]).to eq("/")
      expect(html.at("nav")).to be_nil
    end

    it "follows the dark theme cookie" do
      cookies[:theme] = "dark"

      get dev_layout_preview_path("auth")

      expect(html.at("html")["data-theme"]).to eq("nodeva-dark")
    end
  end

  { "admin" => "Admin navigation", "portal" => "Portal navigation" }.each do |layout, label|
    describe "#{layout} layout" do
      it "renders the app shell: sidebar, top bar, theme toggle and main landmark" do
        get dev_layout_preview_path(layout)

        expect(html.at("html")["data-theme"]).to eq("nodeva-light")
        expect(html.at("body a")["href"]).to eq("#main")

        sidebar = html.at("aside#app-sidebar")
        expect(sidebar["aria-label"]).to eq(label)
        expect(sidebar.at('a.sidebar-link[aria-current="page"]').text).to eq("Dashboard")

        expect(html.at("header").text).to include("#{layout.titleize} preview")
        expect(html.at('button[aria-label="Open navigation"]')["aria-controls"]).to eq("app-sidebar")
        expect(html.at('button[aria-label="Switch to dark mode"]')).to be_present
        expect(html.at("main#main")).to be_present
      end
    end
  end

  describe "app sidebar" do
    it "gives every item a decorative icon and a text label" do
      get dev_layout_preview_path("admin")

      links = html.css("#app-sidebar a.sidebar-link")
      expect(links).not_to be_empty
      links.each do |link|
        expect(link.at('svg[aria-hidden="true"]')).to be_present
        expect(link.at(".sidebar-text").text).to be_present
        expect(link["title"]).to eq(link.at(".sidebar-text").text)
      end
    end

    it "starts expanded with a collapse toggle" do
      get dev_layout_preview_path("admin")

      expect(html.at(".app-shell")["class"]).not_to include("is-collapsed")
      toggle = html.at('button[aria-label="Collapse sidebar"]')
      expect(toggle["aria-expanded"]).to eq("true")
      expect(toggle["aria-controls"]).to eq("app-sidebar")
    end

    it "renders collapsed when the sidebar cookie says so" do
      cookies[:sidebar] = "collapsed"

      get dev_layout_preview_path("admin")

      expect(html.at(".app-shell")["class"]).to include("is-collapsed")
      expect(html.at('button[aria-label="Expand sidebar"]')["aria-expanded"]).to eq("false")
    end
  end
end
