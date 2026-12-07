require "rails_helper"

RSpec.describe "Public pages", type: :request do
  it "renders the home page when signed out" do
    get root_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Sign in")
  end

  def html = Nokogiri::HTML(response.body)

  it "renders published sections in order under the title band and applies page SEO" do
    privacy = create(:page, slug: "privacy", title: "Privacy Policy", status: "published", seo_title: "Privacy | TechDrive", seo_description: "How we handle your information.")
    create(:page_section, page: privacy, heading: "Hidden draft")
    create(:page_section, page: privacy, kind: "hero", heading: "Build something useful", status: "published",
                          cta_label: "Start a Project", cta_url: "/contact")
    create(:page_section, page: privacy, heading: "What we collect", body: "<p>Only what we need.</p>", status: "published")

    get public_page_path("privacy")

    expect(html.at("title").text).to eq("Privacy | TechDrive")
    expect(html.at("meta[name=description]")["content"]).to eq("How we handle your information.")
    expect(html.css("main h1").map(&:text)).to eq([ "Privacy Policy" ])
    expect(html.css("main section:not(.lp-page-hero)").map { it.at("h2").text }).to eq([ "Build something useful", "What we collect" ])
    expect(html.at("main section.lp-hero:not(.lp-page-hero) a[href='/contact']").text).to eq("Start a Project")
    expect(html.text).not_to include("Hidden draft")
  end

  it "shows the fixed home page and never the home page record's sections" do
    SiteSetting.instance.update!(contact_email: "info@techdrive.co.nz")
    home = create(:page, slug: "home")
    create(:page_section, page: home, heading: "Not ready for visitors", status: "published")

    get root_path

    expect(response).to have_http_status(:ok)
    expect(html.css("main h1").map(&:text)).to eq([ "Software built to keep you moving." ])
    expect(html.css("main a[href='/contact']").map { it.text.squish }).to eq([ "Start a project", "Start a project" ])
    expect(html.at("main a[href='/login']").text).to eq("Sign in to your portal")
    expect(html.text).not_to include("Not ready for visitors")

    home.update!(status: "published")
    get root_path
    expect(html.text).not_to include("Not ready for visitors")
  end

  it "leads the home page's services with the first published service and ends with the call to talk" do
    SiteSetting.instance.update!(contact_email: "info@techdrive.co.nz")
    create(:service, name: "Business websites", status: "published")
    create(:service, name: "API integrations", status: "published")
    create(:service, name: "Draft service")

    get root_path

    cards = html.css("ul.lp-bento > li")
    expect(cards.map { it.at("h3").text }).to eq([ "Business websites", "API integrations", "Not sure what you need?" ])
    expect(cards.first["class"]).to include("is-lead")
    expect(html.at("ul.lp-bento")["style"]).to eq("--cta-span: 1")
    expect(html.css("ul.lp-bento a").map { it["href"] }).to eq([ "mailto:info@techdrive.co.nz?subject=Not%20sure%20what%20we%20need" ])
    expect(html.text).not_to include("Draft service")
  end

  it "links the home page to its own sections, the enquiry form and the agency's email, with no other page links" do
    SiteSetting.instance.update!(contact_email: "info@techdrive.co.nz")
    create(:service, name: "Business websites", status: "published")

    get root_path

    expect(%w[ how services portal contact ].map { html.at("main ##{it}")&.name }).to all(be_present)
    expect(html.css("main a").map { it["href"] }).to all(match(%r{\A(#|/login\z|/contact\z|mailto:)}))
    expect(html.css("main a[href^='mailto:']").map { it.text.squish }).to include("Book a call")
    expect(html.css("main a[href^='mailto:']").map { it.text.squish }).not_to include("Start a project")
  end

  it "offers no mail links on the home page when no contact email is set" do
    SiteSetting.instance.update!(contact_email: nil)

    get root_path

    expect(response).to have_http_status(:ok)
    expect(html.css("a[href^='mailto:']")).to be_empty
  end

  it "leaves the services band off the home page when no service is published" do
    get root_path

    expect(html.at("ul.lp-bento")).to be_nil
    expect(html.css("main h2").map(&:text)).to include("Every project takes the same route.", "Your project, on one screen.")
  end

  it "gives supporting pages a title band with a breadcrumb and lede, and alternates content backgrounds" do
    privacy = create(:page, slug: "privacy", title: "Privacy Policy", status: "published", seo_description: "How we approach the work.")
    first = create(:page_section, page: privacy, kind: "intro", heading: "Digital work with a clear purpose.", status: "published")
    second = create(:page_section, page: privacy, kind: "text", heading: "Second", status: "published")

    get public_page_path("privacy")

    hero = html.at("main section.lp-page-hero")
    expect(hero.at("h1").text).to eq("Privacy Policy")
    expect(hero.css('nav[aria-label="Breadcrumb"] li').map { it.text.strip }).to eq([ "Home", "Privacy Policy" ])
    expect(hero.at(".lp-lede").text).to eq("How we approach the work.")
    expect(html.at("#section-#{first.id}")["class"]).not_to include("is-band")
    expect(html.at("#section-#{second.id}")["class"]).to include("is-band")
    expect(html.at("#section-#{first.id}").text).not_to include("who we are")
  end

  it "shows published FAQs in order as disclosure rows, sanitized, and hides the section without them" do
    privacy = create(:page, slug: "privacy", title: "Privacy Policy", status: "published")
    section = create(:page_section, page: privacy, kind: "faqs", heading: "Common questions", status: "published")
    second = create(:faq, question: "Second?", status: "published")
    first = create(:faq, question: "First?", status: "published")
    first.update!(position: 0)
    create(:faq, question: "Draft question?")
    second.answer.update_column(:body, '<p onclick="alert(1)">Safe answer</p><script>alert(2)</script>')

    get public_page_path("privacy")

    rows = html.css("#section-#{section.id} details.lp-faq")
    expect(rows.map { it.at("summary h3").text }).to eq(%w[ First? Second? ])
    expect(rows.last.at(".lp-prose").text).to include("Safe answer")
    expect(response.body).not_to include("Draft question?", "onclick", "<script>alert(2)")

    Faq.update_all(status: "draft")
    get public_page_path("privacy")
    expect(html.at("#section-#{section.id}")).to be_nil
  end

  it "hides empty collections and features whose content is not available" do
    privacy = create(:page, slug: "privacy", title: "Privacy Policy", status: "published")
    %w[ services featured_portfolio testimonials faqs reasons ].each do |kind|
      create(:page_section, page: privacy, kind:, heading: "Empty #{kind}", status: "published")
    end

    get public_page_path("privacy")

    expect(html.css("main section:not(.lp-page-hero)")).to be_empty
    expect(html.at("main h1").text).to eq("Privacy Policy")
  end

  it "shows only published services and escapes text while sanitizing rich content" do
    privacy = create(:page, slug: "privacy", title: "Privacy Policy", status: "published")
    create(:page_section, page: privacy, kind: "services", heading: "What we build", status: "published")
    content = create(:page_section, page: privacy, heading: "<script>unsafe</script>", status: "published")
    content.body.update_column(:body, '<p onclick="alert(1)">Safe copy</p><script>alert(2)</script>')
    create(:service, name: "A useful website", status: "published")
    create(:service, name: "Draft service")

    get public_page_path("privacy")

    expect(html.at("main ul[aria-label=Services]").text).to include("A useful website")
    expect(html.at("main").text).not_to include("Draft service")
    expect(html.text).to include("<script>unsafe</script>", "Safe copy")
    expect(response.body).not_to include("<script>unsafe", "onclick=")
    expect(html.css("main script, main [onclick]")).to be_empty
  end

  it "does not add queries for each section or service" do
    privacy = create(:page, slug: "privacy", title: "Privacy Policy", status: "published")
    create(:page_section, page: privacy, kind: "hero", status: "published", media_asset: create(:media_asset))
    create(:page_section, page: privacy, kind: "services", status: "published")
    create(:service, :with_image, status: "published")
    count_queries = lambda do
      count = 0
      callback = ->(*, payload) { count += 1 unless payload[:cached] || payload[:name].in?(%w[ SCHEMA TRANSACTION ]) }
      ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { get public_page_path("privacy") }
      expect(response).to have_http_status(:ok)
      count
    end
    baseline = count_queries.call
    3.times do
      create(:page_section, page: privacy, kind: "hero", status: "published", media_asset: create(:media_asset))
      create(:service, :with_image, status: "published")
    end

    expect(count_queries.call).to eq(baseline)
  end

  it "does not render unsafe CTA links even if stored data bypassed validation" do
    privacy = create(:page, slug: "privacy", title: "Privacy Policy", status: "published")
    hero = create(:page_section, page: privacy, kind: "hero", status: "published",
                                 cta_label: "Unsafe primary", cta_url: "/contact",
                                 secondary_cta_label: "Unsafe secondary", secondary_cta_url: "/services")
    cta = create(:page_section, page: privacy, kind: "cta", status: "published", cta_label: "Unsafe CTA", cta_url: "/contact")
    hero.update_columns(cta_url: "javascript:alert(1)", secondary_cta_url: "//evil.example")
    cta.update_column(:cta_url, "data:text/html,unsafe")

    get public_page_path("privacy")

    expect(html.css("main section:not(.lp-page-hero) a")).to be_empty
  end

  it "serves published legal pages, and a notice kept out of search for one not yet written" do
    privacy = create(:page, slug: "privacy", title: "Privacy Policy", status: "published")
    create(:page_section, page: privacy, heading: "What we collect", body: "<p>Only what we need.</p>", status: "published")
    terms = create(:page, slug: "terms", title: "Terms of Service")
    create(:page_section, page: terms, heading: "Draft wording", status: "published")
    SiteSetting.instance.update!(contact_email: "info@techdrive.dev")

    get public_page_path("privacy")
    expect(response).to have_http_status(:ok)
    expect(html.at("main h1").text).to eq("Privacy Policy")
    expect(html.at(".rich-text").text).to include("Only what we need.")
    expect(html.at("meta[name=robots]")).to be_nil

    get public_page_path("terms")
    expect(response).to have_http_status(:ok)
    expect(html.at("main h1").text).to eq("Terms of Service")
    expect(html.at("main").text.squish).to include("This page is being written. Until it's ready, email info@techdrive.dev with any questions.")
    expect(html.at("main a[href^='mailto:info@techdrive.dev']")).to be_present
    expect(html.at("meta[name=robots]")["content"]).to eq("noindex")
    expect(html.at("title").text).to eq("Terms of Service · TechDrive")
    expect(response.body).not_to include("Draft wording")

    get "/not-a-page"
    expect(response).to have_http_status(:not_found)
  end

  it "answers the cookie policy with the notice even before its row exists" do
    get public_page_path("cookies")

    expect(response).to have_http_status(:ok)
    expect(html.at("main h1").text).to eq("Cookie Policy")
    expect(html.at("main").text.squish).to include("This page is being written.")
    expect(html.at("main").text).not_to include("Until it's ready")
    expect(html.at("meta[name=robots]")["content"]).to eq("noindex")
    expect(Page.exists?(slug: "cookies")).to be(false)
  end

  it "no longer serves the removed pages, even where their rows remain, and /contact is the enquiry form" do
    %w[ about process pricing contact ].each { create(:page, slug: it, title: "Old #{it}", status: "published") }
    create(:service, name: "Business websites", status: "published")

    [ "/about", "/process", "/pricing", "/services", "/services/business-websites" ].each do |path|
      get path
      expect(response).to have_http_status(:not_found), path
    end

    get "/contact"
    expect(html.at("h1").text).to eq("Start a project")
    expect(response.body).not_to include("Old contact")
  end
end
