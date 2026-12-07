require "rails_helper"

RSpec.describe Page do
  describe ".ensure_system_pages!" do
    it "creates the four pages as drafts once, in site order, and keeps existing rows" do
      Page.ensure_system_pages!
      Page.find_by!(slug: "privacy").update!(title: "Privacy notice")
      create(:page, slug: "about", title: "About")
      Page.ensure_system_pages!

      expect(Page.in_site_order.pluck(:slug)).to eq(%w[ home privacy terms cookies ])
      expect(Page.find_by!(slug: "privacy").title).to eq("Privacy notice")
      expect(Page.find_by!(slug: "terms")).to have_attributes(title: "Terms of Service", status: "draft", system: true)
      expect(Page.find_by!(slug: "cookies")).to have_attributes(title: "Cookie Policy", status: "draft", system: true)
    end
  end

  it "validates the title and SEO lengths" do
    page = build(:page, title: "", seo_title: "a" * 71, seo_description: "a" * 161)

    expect(page).not_to be_valid
    expect(page.errors.attribute_names).to include(:title, :seo_title, :seo_description)
  end

  it "refuses an unknown status at the database" do
    page = create(:page)

    expect { page.update_column(:status, "archived") }.to raise_error(ActiveRecord::StatementInvalid, /pages_status_check/)
  end

  it "lists its sections in order" do
    page = create(:page)
    second = create(:page_section, page:, position: 2)
    first = create(:page_section, page:, position: 1)

    expect(page.page_sections).to eq([ first, second ])
  end
end
