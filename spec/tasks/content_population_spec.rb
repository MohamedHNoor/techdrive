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

      expect(Page.published.pluck(:slug)).to match_array(%w[home about process pricing contact])
      expect(Page.drafts.pluck(:slug)).to match_array(%w[privacy terms])
      expect(Service.published.count).to eq(7)
      expect(Service.all).to all(satisfy { it.image.attached? && it.image_alt.present? })
      expect(MediaAsset.count).to eq(7)
      expect(Page.find_by!(slug: "home").page_sections.find_by!(kind: "hero").media_asset).to be_nil
      expect(PageSection.where(kind: %w[featured_portfolio testimonials]).published).to be_empty
      home = Page.find_by!(slug: "home")
      expect(home.seo_title).to eq("Web Design & Custom Software in New Zealand | Nodeva Digital")
      expect(home.page_sections.find_by!(kind: "faqs")).to be_published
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
      section = home.page_sections.find_by!(kind: "hero")
      section.update!(heading: "Our own headline")
      service = Service.find_by!(name: "Business websites")
      service.update!(name: "Renamed websites", summary: "Our edited summary")
      Service.find_by!(name: "API integrations").destroy!
      settings = SiteSetting.instance
      settings.update!(default_seo_title: "Our own title", contact_email: "hello@example.test")
      link = NavigationLink.find_by!(location: "header", label: "About")
      link.update!(url: "/about#team", status: "draft")
      link_count = NavigationLink.count

      populate

      expect(home.reload.attributes).to include("seo_title" => "Our edited title", "status" => "draft")
      expect(section.reload.heading).to eq("Our own headline")
      expect(service.reload.summary).to eq("Our edited summary")
      expect(Service.count).to eq(6)
      expect(Service.find_by(name: "API integrations")).to be_nil
      expect(settings.reload.attributes).to include("default_seo_title" => "Our own title", "contact_email" => "hello@example.test")
      expect(link.reload.attributes).to include("url" => "/about#team", "status" => "draft")
      expect(NavigationLink.count).to eq(link_count)
    end

    it "leaves edited page and service metadata alone even when their copy is empty" do
      Page.ensure_system_pages!
      Service.seed_defaults!
      about = Page.find_by!(slug: "about")
      about.update!(seo_title: "A title we chose")
      service = Service.find_by!(name: "Business websites")
      service.update!(seo_description: "A description we chose")
      SiteSetting.instance.update!(contact_email: "hello@example.test")

      populate

      expect(about.reload.seo_title).to eq("A title we chose")
      expect(about).to be_draft
      expect(about.page_sections).to be_empty
      expect(service.reload.seo_description).to eq("A description we chose")
      expect(service).to be_draft
      contact = Page.find_by!(slug: "contact")
      expect(contact.seo_description).not_to include("info@nodevadigital.co.nz")
      expect(contact.page_sections.first.body.to_plain_text).to include("email link below")
    end
  end
end
