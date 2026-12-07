require "rails_helper"

RSpec.describe "Development content population", type: :model do
  def populate
    load Rails.root.join("db/content/populate.rb")
  end

  it "refuses non-development execution before writing records" do
    expect { populate }.to raise_error(SystemExit)
    expect(Page.count).to eq(0)
    expect(Service.count).to eq(0)
    expect(MediaAsset.count).to eq(0)
    expect(SiteSetting.count).to eq(0)
  end

  context "with development enabled on the isolated test database" do
    before { allow(Rails.env).to receive(:development?).and_return(true) }

    it "populates an empty CMS once and leaves unavailable content unpublished" do
      populate

      expect(Page.published.pluck(:slug)).to eq(%w[ home ])
      expect(Page.drafts.pluck(:slug)).to match_array(%w[privacy terms cookies])
      expect(Service.published.count).to eq(7)
      expect(Service.all).to all(satisfy { it.image.attached? && it.image_alt.present? })
      expect(MediaAsset.count).to eq(7)
      expect(PageSection.where(kind: %w[featured_portfolio testimonials]).published).to be_empty
      home = Page.find_by!(slug: "home")
      expect(home.seo_title).to eq("Web Design & Custom Software in New Zealand | TechDrive")
      expect(home.page_sections).to be_empty
      expect(NavigationLink.for_location("header").map { [ it.label, it.url ] })
        .to eq([ [ "How we work", "/#how" ], [ "Services", "/#services" ], [ "Client portal", "/#portal" ], [ "Contact", "/contact" ] ])
      expect(Faq.published.ordered.count).to eq(7)
      copy = [ home.seo_description, *home.page_sections.flat_map { [ it.heading, it.subheading, it.body.to_plain_text ] },
               *Faq.all.flat_map { [ it.question, it.answer.to_plain_text ] } ].compact.join(" ")
      expect(copy).not_to match(/[$%]|\d+\s*(?:days?|weeks?|months?)/)
      models = [ Page, PageSection, Service, MediaAsset, NavigationLink, Faq, ActionText::RichText, ActiveStorage::Blob, ActiveStorage::Attachment ]
      counts = models.map(&:count)

      populate

      expect(models.map(&:count)).to eq(counts)
    end

    it "preserves edits and tolerates renamed or deleted services on reruns" do
      populate
      home = Page.find_by!(slug: "home")
      home.update!(seo_title: "Our edited title", status: "draft")
      service = Service.find_by!(name: "Business websites")
      service.update!(name: "Renamed websites", summary: "Our edited summary")
      Service.find_by!(name: "API integrations").destroy!
      settings = SiteSetting.instance
      settings.update!(default_seo_title: "Our own title", contact_email: "hello@example.test")
      link = NavigationLink.find_by!(location: "header", label: "How we work")
      link.update!(url: "/#process", status: "draft")
      link_count = NavigationLink.count

      populate

      expect(home.reload.attributes).to include("seo_title" => "Our edited title", "status" => "draft")
      expect(service.reload.summary).to eq("Our edited summary")
      expect(Service.count).to eq(6)
      expect(Service.find_by(name: "API integrations")).to be_nil
      expect(settings.reload.attributes).to include("default_seo_title" => "Our own title", "contact_email" => "hello@example.test")
      expect(link.reload.attributes).to include("url" => "/#process", "status" => "draft")
      expect(NavigationLink.count).to eq(link_count)
    end

    it "leaves edited page and service metadata alone even when their copy is empty" do
      Page.ensure_system_pages!
      Service.seed_defaults!
      home = Page.find_by!(slug: "home")
      home.update!(seo_title: "A title we chose")
      service = Service.find_by!(name: "Business websites")
      service.update!(seo_description: "A description we chose")
      SiteSetting.instance.update!(contact_email: "hello@example.test")

      populate

      expect(home.reload.seo_title).to eq("A title we chose")
      expect(home).to be_draft
      expect(home.page_sections).to be_empty
      expect(service.reload.seo_description).to eq("A description we chose")
      expect(service).to be_draft
    end

    it "leaves header links someone edited alone" do
      edited = create(:navigation_link, label: "Our pricing", url: "/pricing", status: "published")

      populate

      expect(edited.reload).to have_attributes(url: "/pricing", status: "published")
      expect(NavigationLink.for_location("header").map(&:label)).to eq([ "Our pricing", "How we work", "Services", "Client portal", "Contact" ])
    end
  end
end
