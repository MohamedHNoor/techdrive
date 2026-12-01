require "rails_helper"

RSpec.describe "Public layout", type: :request do
  it "starts dark with a skip link, main landmark, navigation and footer" do
    create(:navigation_link, label: "Home", url: "/", status: "published")
    get root_path

    html = Nokogiri::HTML(response.body)
    expect(html.at("html")["lang"]).to eq("en-NZ")
    expect(html.at("html")["data-theme"]).to eq("nodeva-dark")

    first_link = html.at("body a")
    expect(first_link.text.strip).to eq("Skip to content")
    expect(first_link["href"]).to eq("#main")

    expect(html.at("main#main")).to be_present
    expect(html.at('nav[aria-label="Primary"] a[aria-current="page"]').text).to eq("Home")
    expect(html.at("footer").text).to include("© #{Date.current.year} Nodeva Digital")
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
      expect(html.css("footer nav a")).to be_empty
      expect(response.body).not_to include("Draft link")
    end

    it "shows the contact link as a button in the header and at the end of the mobile menu" do
      create(:navigation_link, label: "About", url: "/about", status: "published")
      create(:navigation_link, label: "Contact", url: "/contact", status: "published")

      get root_path

      expect(html.css('nav[aria-label="Primary"] a').map(&:text)).to eq(%w[ About ])
      expect(html.at("header .site-pill a.lp-btn[href='/contact']").text).to eq("Contact")
      expect(html.css("#public-drawer ul a").map(&:text)).to eq(%w[ About ])
      expect(html.at("#public-drawer a.lp-btn[href='/contact']").text).to eq("Contact")
    end

    it "marks new-tab links for screen readers and keeps the opener out" do
      create(:navigation_link, label: "GitHub", url: "https://github.com/nodeva", new_tab: true, status: "published")

      get root_path
      link = html.at('nav[aria-label="Primary"] a')

      expect(link["target"]).to eq("_blank")
      expect(link["rel"]).to eq("noopener noreferrer")
      expect(link.at(".sr-only").text).to eq(" (opens in a new tab)")
      expect(link["aria-current"]).to be_nil
    end

    it "renders no navigation lists or empty footer groups without content" do
      get root_path

      expect(html.at('nav[aria-label="Primary"]')).to be_nil
      expect(html.at("#public-drawer ul")).to be_nil
      expect(html.at("footer").text).not_to include("Explore", "Contact", "Follow")
      expect(html.at("footer").text).to include("Nodeva Digital")
      expect(SiteSetting.count).to eq(0)
    end

    it "shows the agency's phone, address and social links, escaped, but not the email" do
      SiteSetting.instance.update!(agency_name: "Nodeva <b>Digital</b>", contact_email: "hello@nodeva.example",
                                   phone: "+64 9 123 4567", address: "1 Queen Street\nAuckland",
                                   social_link_linkedin: "https://www.linkedin.com/company/nodeva")

      get root_path
      footer = html.at("footer")

      expect(footer.at("a[href^='mailto:']")).to be_nil
      expect(footer.at("a[href='tel:+6491234567']").text).to eq("+64 9 123 4567")
      expect(footer.at("address").text).to eq("1 Queen Street\nAuckland")
      social = footer.at("a[href='https://www.linkedin.com/company/nodeva']")
      expect(social.text).to include("LinkedIn")
      expect(social["rel"]).to eq("noopener noreferrer me")
      expect(footer.text).to include("© #{Date.current.year} Nodeva <b>Digital</b>")
      expect(response.body).not_to include("<b>Digital</b>")
    end

    it "links only published legal pages in the footer" do
      create(:page, slug: "privacy", title: "Privacy Policy", status: "published")
      create(:page, slug: "terms", title: "Terms and Conditions", status: "draft")
      create(:page, slug: "about", title: "About", status: "published")
      create(:service, name: "Business websites", status: "published")

      get root_path
      legal = html.at('footer nav[aria-label="Legal"]')

      expect(legal.css("a").map { [ it.text, it["href"] ] }).to eq([ [ "Privacy Policy", "/privacy" ] ])
      expect(html.css("footer nav").size).to eq(1)
      expect(html.at("footer").text).not_to include("Terms and Conditions", "Business websites")
    end

    it "loads links and settings in a constant number of queries" do
      count_queries = lambda do
        queries = 0
        callback = ->(*, payload) { queries += 1 unless payload[:name].in?(%w[ SCHEMA TRANSACTION ]) || payload[:cached] }
        ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { get root_path }
        queries
      end

      create(:navigation_link, status: "published")
      baseline = count_queries.call
      create_list(:navigation_link, 3, status: "published")
      expect(count_queries.call).to eq(baseline)
    end
  end
end
