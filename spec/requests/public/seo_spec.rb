require "rails_helper"

RSpec.describe "Public SEO tags", type: :request do
  def html = Nokogiri::HTML(response.body)
  def meta(property) = html.at("meta[property='#{property}'], meta[name='#{property}']")&.[]("content")
  def json_ld = html.css("script[type='application/ld+json']").map { JSON.parse(it.text) }

  it "gives the homepage a canonical URL, matching social tags and agency structured data" do
    SiteSetting.instance.update!(agency_name: "Nodeva Digital", contact_email: "info@nodevadigital.co.nz",
                                 default_seo_description: "Websites and software for NZ businesses.",
                                 social_link_linkedin: "https://www.linkedin.com/company/nodeva")
    create(:page, slug: "home", status: "published", seo_title: "Web Design & Custom Software in New Zealand | Nodeva Digital")

    get root_path

    expect(html.css("link[rel=canonical]").map { it["href"] }).to eq([ "http://www.example.com/" ])
    expect(meta("og:title")).to eq("Web Design & Custom Software in New Zealand | Nodeva Digital")
    expect(meta("twitter:title")).to eq(meta("og:title"))
    expect([ meta("description"), meta("og:description"), meta("twitter:description") ].uniq).to eq([ "Websites and software for NZ businesses." ])
    expect(meta("og:url")).to eq("http://www.example.com/")
    expect(meta("og:locale")).to eq("en_NZ")
    expect(meta("og:image")).to eq("http://www.example.com/icon.png")

    graph = json_ld.sole.fetch("@graph")
    business = graph.find { it["@type"] == "ProfessionalService" }
    expect(business).to include("name" => "Nodeva Digital", "url" => "http://www.example.com/", "email" => "info@nodevadigital.co.nz",
                                "areaServed" => { "@type" => "Country", "name" => "New Zealand" },
                                "sameAs" => [ "https://www.linkedin.com/company/nodeva" ])
    expect(business).not_to have_key("telephone")
    expect(graph.find { it["@type"] == "WebSite" }).to include("url" => "http://www.example.com/")
  end

  it "keeps the canonical URL free of query strings and gives supporting pages no agency data" do
    create(:page, slug: "about", title: "About", status: "published", seo_description: "How we work.")

    get "/about?utm_source=newsletter"

    expect(html.at("link[rel=canonical]")["href"]).to eq("http://www.example.com/about")
    expect(meta("og:description")).to eq("How we work.")
    expect(json_ld).to be_empty
  end

  it "serves public pages at one address only, without format suffixes" do
    create(:page, slug: "about", title: "About", status: "published")
    service = create(:service, name: "Business websites", status: "published")

    [ "/about.html", "/services.html", "/services/#{service.slug}.html" ].each do |path|
      get path
      expect(response).to have_http_status(:not_found), path
    end
    get "/about"
    expect(html.at("link[rel=canonical]")["href"]).to eq("http://www.example.com/about")
  end

  it "describes services with their own title and summary" do
    service = create(:service, name: "Business websites", status: "published", summary: "Sites that bring in enquiries.")

    get service_path(service.slug)

    expect(html.at("link[rel=canonical]")["href"]).to eq("http://www.example.com/services/business-websites")
    expect(meta("og:description")).to eq("Sites that bring in enquiries.")
  end

  it "adds FAQ structured data for published questions only" do
    home = create(:page, slug: "home", status: "published")
    create(:page_section, page: home, kind: "faqs", heading: "Common questions", status: "published")
    create(:faq, question: "Do you work outside New Zealand?", answer: "<p>Yes, <strong>remotely</strong>.</p>", status: "published")
    create(:faq, question: "Draft?", status: "draft")

    get root_path

    faq_page = json_ld.find { it["@type"] == "FAQPage" }
    expect(faq_page["mainEntity"]).to eq([ { "@type" => "Question", "name" => "Do you work outside New Zealand?",
                                             "acceptedAnswer" => { "@type" => "Answer", "text" => "Yes, remotely." } } ])
  end

  it "shows only the first FAQ section, with one FAQPage block" do
    home = create(:page, slug: "home", status: "published")
    first = create(:page_section, page: home, kind: "faqs", heading: "Questions", status: "published")
    second = create(:page_section, page: home, kind: "faqs", heading: "More questions", status: "published")
    create(:faq, question: "Do you work outside New Zealand?", status: "published")

    get root_path

    expect(html.at("#section-#{first.id}")).to be_present
    expect(html.at("#section-#{second.id}")).to be_nil
    expect(html.css("details.lp-faq").size).to eq(1)
    expect(json_ld.count { it["@type"] == "FAQPage" }).to eq(1)
  end

  it "keeps stored text from closing the structured data script" do
    SiteSetting.instance.update!(agency_name: "Nodeva</script><script>alert(1)</script>")
    create(:page, slug: "home", status: "published")

    get root_path

    expect(response.body).not_to include("</script><script>alert(1)")
    expect(json_ld.sole.fetch("@graph").first["name"]).to eq("Nodeva</script><script>alert(1)</script>")
  end
end
