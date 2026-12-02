require "rails_helper"

RSpec.describe "Public pages", type: :request do
  it "renders the home page when signed out" do
    get root_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Sign in")
  end

  def html = Nokogiri::HTML(response.body)

  it "renders published sections in order and applies page SEO" do
    home = create(:page, slug: "home", status: "published", seo_title: "Websites by Nodeva", seo_description: "Made around your business.")
    create(:page_section, page: home, heading: "Hidden draft")
    create(:page_section, page: home, kind: "hero", heading: "Build something useful", status: "published",
                          cta_label: "Start a Project", cta_url: "/contact")
    create(:page_section, page: home, heading: "About our work", body: "<p>Useful software.</p>", status: "published")

    get root_path

    expect(html.at("title").text).to eq("Websites by Nodeva")
    expect(html.at("meta[name=description]")["content"]).to eq("Made around your business.")
    expect(html.css("main h1").map(&:text)).to eq([ "Build something useful" ])
    expect(html.css("main section").map { it.at("h1, h2").text }).to eq([ "Build something useful", "About our work" ])
    expect(html.at("main a[href='/contact']").text).to eq("Start a Project")
    expect(html.text).not_to include("Hidden draft")
  end

  it "does not expose the sections of an unpublished homepage" do
    home = create(:page, slug: "home")
    create(:page_section, page: home, heading: "Not ready for visitors", status: "published")

    get root_path

    expect(response).to have_http_status(:ok)
    expect(html.at("main h1").text).to eq("Nodeva Digital")
    expect(html.text).not_to include("Not ready for visitors")
  end

  it "gives supporting pages a title band with a breadcrumb and lede, and alternates content backgrounds" do
    about = create(:page, slug: "about", title: "About", status: "published", seo_description: "How we approach the work.")
    first = create(:page_section, page: about, kind: "intro", heading: "Digital work with a clear purpose.", status: "published")
    second = create(:page_section, page: about, kind: "text", heading: "Second", status: "published")

    get public_page_path("about")

    hero = html.at("main section.lp-page-hero")
    expect(hero.at("h1").text).to eq("About")
    expect(hero.css('nav[aria-label="Breadcrumb"] li').map { it.text.strip }).to eq(%w[ Home About ])
    expect(hero.at(".lp-lede").text).to eq("How we approach the work.")
    expect(html.at("#section-#{first.id}")["class"]).not_to include("is-band")
    expect(html.at("#section-#{second.id}")["class"]).to include("is-band")
    expect(html.at("#section-#{first.id}").text).not_to include("who we are")
  end

  it "shows published FAQs in order as disclosure rows, sanitized, and hides the section without them" do
    home = create(:page, slug: "home", status: "published")
    section = create(:page_section, page: home, kind: "faqs", heading: "Common questions", status: "published")
    second = create(:faq, question: "Second?", status: "published")
    first = create(:faq, question: "First?", status: "published")
    first.update!(position: 0)
    create(:faq, question: "Draft question?")
    second.answer.update_column(:body, '<p onclick="alert(1)">Safe answer</p><script>alert(2)</script>')

    get root_path

    rows = html.css("#section-#{section.id} details.lp-faq")
    expect(rows.map { it.at("summary h3").text }).to eq(%w[ First? Second? ])
    expect(rows.last.at(".lp-prose").text).to include("Safe answer")
    expect(response.body).not_to include("Draft question?", "onclick", "<script>alert(2)")

    Faq.update_all(status: "draft")
    get root_path
    expect(html.at("#section-#{section.id}")).to be_nil
  end

  it "hides empty collections and features whose content is not available" do
    home = create(:page, slug: "home", status: "published")
    %w[ services featured_portfolio testimonials faqs reasons ].each do |kind|
      create(:page_section, page: home, kind:, heading: "Empty #{kind}", status: "published")
    end

    get root_path

    expect(html.css("main section:not(.lp-page-hero)")).to be_empty
    expect(html.at("main h1").text).to eq("Nodeva Digital")
    expect(html.at('nav[aria-label="Breadcrumb"]')).to be_nil
  end

  it "shows only published services and escapes text while sanitizing rich content" do
    home = create(:page, slug: "home", status: "published")
    create(:page_section, page: home, kind: "services", heading: "What we build", status: "published")
    content = create(:page_section, page: home, heading: "<script>unsafe</script>", status: "published")
    content.body.update_column(:body, '<p onclick="alert(1)">Safe copy</p><script>alert(2)</script>')
    create(:service, name: "A useful website", status: "published")
    create(:service, name: "Draft service")

    get root_path

    expect(html.at("ul[aria-label=Services]").text).to include("A useful website")
    expect(html.text).not_to include("Draft service")
    expect(html.text).to include("<script>unsafe</script>", "Safe copy")
    expect(response.body).not_to include("<script>unsafe", "onclick=")
    expect(html.css("main script, main [onclick]")).to be_empty
  end

  it "does not add queries for each section or service image" do
    home = create(:page, slug: "home", status: "published")
    create(:page_section, page: home, kind: "hero", status: "published", media_asset: create(:media_asset))
    create(:page_section, page: home, kind: "services", status: "published")
    create(:service, :with_image, status: "published")
    count_queries = lambda do
      count = 0
      callback = ->(*, payload) { count += 1 unless payload[:cached] || payload[:name].in?(%w[ SCHEMA TRANSACTION ]) }
      ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { get root_path }
      expect(response).to have_http_status(:ok)
      count
    end
    baseline = count_queries.call
    3.times do
      create(:page_section, page: home, kind: "hero", status: "published", media_asset: create(:media_asset))
      create(:service, :with_image, status: "published")
    end

    expect(count_queries.call).to eq(baseline)
  end

  it "does not render unsafe CTA links even if stored data bypassed validation" do
    home = create(:page, slug: "home", status: "published")
    hero = create(:page_section, page: home, kind: "hero", status: "published",
                                 cta_label: "Unsafe primary", cta_url: "/contact",
                                 secondary_cta_label: "Unsafe secondary", secondary_cta_url: "/services")
    cta = create(:page_section, page: home, kind: "cta", status: "published", cta_label: "Unsafe CTA", cta_url: "/contact")
    hero.update_columns(cta_url: "javascript:alert(1)", secondary_cta_url: "//evil.example")
    cta.update_column(:cta_url, "data:text/html,unsafe")

    get root_path

    expect(html.css("main a")).to be_empty
  end

  it "serves published supporting pages and keeps drafts and unknown pages private" do
    about = create(:page, slug: "about", title: "About", status: "published")
    create(:page_section, page: about, heading: "Our approach", body: "<p>We start with your goals.</p>", status: "published")
    create(:page, slug: "privacy")

    get public_page_path("about")
    expect(response).to have_http_status(:ok)
    expect(html.at("main h1").text).to eq("About")
    expect(html.at(".rich-text").text).to include("We start with your goals.")

    get public_page_path("privacy")
    expect(response).to have_http_status(:not_found)
    get "/not-a-page"
    expect(response).to have_http_status(:not_found)
  end

  it "shows the configured contact email as a working mail link" do
    create(:page, slug: "contact", title: "Contact", status: "published")
    SiteSetting.instance.update!(contact_email: "info@nodevadigital.co.nz")

    get public_page_path("contact")

    expect(html.at("main a[href='mailto:info@nodevadigital.co.nz']")).to be_present
  end
end
