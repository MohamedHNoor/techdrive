require "rails_helper"

RSpec.describe "Public layout", type: :request do
  it "starts dark with a skip link, main landmark, navigation and footer" do
    create(:navigation_link, label: "Home", url: "/", status: "published")
    get root_path

    html = Nokogiri::HTML(response.body)
    expect(html.at("html")["lang"]).to eq("en-NZ")
    expect(html.at("html")["data-theme"]).to eq("techdrive-dark")

    first_link = html.at("body a")
    expect(first_link.text.strip).to eq("Skip to content")
    expect(first_link["href"]).to eq("#main")

    expect(html.at("main#main")).to be_present
    expect(html.at('nav[aria-label="Primary"] a[aria-current="page"]').text).to eq("Home")
    expect(html.at("footer").text).to include("© #{Date.current.year} TechDrive")
  end

  it "keys the public styles to its body, with nothing layout-specific on <html>" do
    get root_path

    html = Nokogiri::HTML(response.body)
    expect(html.at("html").attributes.keys).to contain_exactly("lang", "data-theme")
    expect(html.at("body")["class"].split).to include("lp-site")
  end

  it "links the favicon set, and each file is in public/" do
    get root_path

    links = Nokogiri::HTML(response.body).css("head link[rel=icon], head link[rel=apple-touch-icon]")
    expect(links.map { [ it["rel"], it["href"], it["type"] ] }).to eq([ [ "icon", "/favicon.ico", nil ], [ "icon", "/icon.svg", "image/svg+xml" ],
                                                                     [ "apple-touch-icon", "/apple-touch-icon.png", nil ] ])
    links.each { expect(Rails.public_path.join(it["href"].delete_prefix("/"))).to exist }
    expect(Rails.public_path.join("favicon.ico").binread(4).bytes).to eq([ 0, 0, 1, 0 ])
  end

  it "has no theme toggle" do
    get root_path

    expect(Nokogiri::HTML(response.body).at('button[aria-label^="Switch to"]')).to be_nil
  end

  describe "navigation links and agency details" do
    def html = Nokogiri::HTML(response.body)

    it "shows published header links in order in both navs, and no draft" do
      create(:navigation_link, label: "Services", url: "/services", status: "published")
      create(:navigation_link, label: "Draft link", url: "/draft")
      create(:navigation_link, label: "Portfolio", url: "/portfolio", status: "published")

      get root_path

      expect(html.css('nav[aria-label="Primary"] a').map(&:text)).to eq(%w[ Services Portfolio ])
      expect(html.css("#public-drawer ul a").map(&:text)).to eq(%w[ Services Portfolio ])
      expect(html.at('footer nav[aria-label="Explore"]')).to be_nil
      expect(response.body).not_to include("Draft link")
    end

    it "opens the enquiry form from a Start a project button in the header and at the end of the mobile menu" do
      SiteSetting.instance.update!(contact_email: "info@techdrive.dev")
      create(:navigation_link, label: "How we work", url: "/#how", status: "published")
      create(:navigation_link, label: "Contact", url: "/contact", status: "published")

      get root_path

      expect(html.css('nav[aria-label="Primary"] a').map(&:text)).to eq([ "How we work", "Contact" ])
      expect(html.at("header .site-pill a.lp-btn[href='/contact']").text).to eq("Start a project")
      expect(html.css("#public-drawer ul a").map(&:text)).to eq([ "How we work", "Contact" ])
      expect(html.at("#public-drawer a.lp-btn[href='/contact']").text).to eq("Start a project")
      expect(html.at("header a[href^='mailto:'], #public-drawer a[href^='mailto:']")).to be_nil
    end

    it "keeps the Start a project button when no contact email is set, and marks the Contact link current on the form" do
      create(:navigation_link, label: "Contact", url: "/contact", status: "published")

      get contact_path

      expect(html.at("header .site-pill a.lp-btn[href='/contact']").text).to eq("Start a project")
      expect(html.at('nav[aria-label="Primary"] a[href="/contact"]')["aria-current"]).to eq("page")
    end

    it "marks new-tab links for screen readers and keeps the opener out" do
      create(:navigation_link, label: "GitHub", url: "https://github.com/techdrive", new_tab: true, status: "published")

      get root_path
      link = html.at('nav[aria-label="Primary"] a')

      expect(link["target"]).to eq("_blank")
      expect(link["rel"]).to eq("noopener noreferrer")
      expect(link.at(".sr-only").text).to eq(" (opens in a new tab)")
      expect(link["aria-current"]).to be_nil
    end

    it "renders no navigation lists without content" do
      get root_path

      expect(html.at('nav[aria-label="Primary"]')).to be_nil
      expect(html.at("#public-drawer ul")).to be_nil
      expect(html.at("footer").text).not_to include("Services", "Explore", "Contact", "Follow")
      expect(html.at("footer").text).to include("TechDrive")
      expect(SiteSetting.count).to eq(0)
    end

    it "keeps the footer to the copyright line, escaped, and the three legal links, published or not" do
      SiteSetting.instance.update!(agency_name: "TechDrive <b>Digital</b>", contact_email: "hello@techdrive.example",
                                   phone: "+64 9 123 4567", address: "1 Queen Street\nAuckland",
                                   social_link_linkedin: "https://www.linkedin.com/company/techdrive")
      create(:page, slug: "privacy", title: "Privacy Policy", status: "published")
      create(:page, slug: "terms", title: "Terms of Service", status: "draft")
      create(:service, name: "Business websites", status: "published")
      create(:navigation_link, label: "How we work", url: "/#how", status: "published")

      get root_path
      footer = html.at("footer")

      expect(footer.at("p").text).to eq("© #{Date.current.year} TechDrive <b>Digital</b>. All rights reserved.")
      expect(response.body).not_to include("<b>Digital</b>")
      expect(footer.css("a").map { [ it.text, it["href"] ] })
        .to eq([ [ "Terms of service", "/terms" ], [ "Privacy", "/privacy" ], [ "Cookies", "/cookies" ] ])
      expect(footer.at('nav[aria-label="Legal"]')).to be_present
      expect(footer.css("svg, img, h2, address, form, button")).to be_empty
      expect(footer.text).not_to include("Business websites", "How we work", "+64 9 123 4567", "LinkedIn", "Sign in")
    end

    it "offers no sign in or sign out in the footer, and marks the current legal page" do
      sign_in_as(create(:user))

      get public_page_path("cookies")

      expect(html.at("footer").text).not_to include("Sign out", "Sign in")
      expect(html.at("footer form, footer button")).to be_nil
      expect(html.at("footer a[aria-current='page']").text).to eq("Cookies")
    end

    it "offers sign in in the bar and the mobile menu to visitors who are signed out, and sign out once signed in" do
      get root_path

      expect(html.at(".site-pill a[href='/login']").text).to eq("Sign in")
      expect(html.at("#public-drawer a[href='/login']").text).to eq("Sign in")
      expect(html.at("header form[action='/logout']")).to be_nil

      sign_in_as(create(:user))
      get root_path

      expect(html.at("header a[href='/login']")).to be_nil
      expect(html.css("header form[action='/logout'] button").map(&:text)).to eq([ "Sign out", "Sign out" ])
      expect(html.at(".site-pill form[action='/logout'] input[name=_method]")["value"]).to eq("delete")
    end

    it "loads links and settings in a constant number of queries" do
      count_queries = lambda do
        queries = 0
        callback = ->(*, payload) { queries += 1 unless payload[:name].in?(%w[ SCHEMA TRANSACTION ]) || payload[:cached] }
        ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { get root_path }
        queries
      end

      create(:navigation_link, status: "published")
      create(:service, status: "published")
      baseline = count_queries.call
      create_list(:navigation_link, 3, status: "published")
      create_list(:service, 3, status: "published")
      expect(count_queries.call).to eq(baseline)
    end
  end
end
