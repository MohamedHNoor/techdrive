require "rails_helper"

RSpec.describe NavigationLink do
  it "validates its fields" do
    link = described_class.new(location: "sidebar", label: "a" * 41, url: "http://example.test")

    expect(link).not_to be_valid
    expect(link.errors.attribute_names).to include(:location, :label, :url)
  end

  it "orders within each location and lists only published links" do
    header_one = create(:navigation_link, status: "published")
    create(:navigation_link, status: "draft")
    header_three = create(:navigation_link, status: "published")
    footer = create(:navigation_link, location: "footer", status: "published")

    expect([ header_one.position, header_three.position, footer.position ]).to eq([ 1, 3, 1 ])
    expect(described_class.for_location("header")).to eq([ header_one, header_three ])
    expect(described_class.for_location("footer")).to eq([ footer ])
  end

  it "refuses an unknown location at the database" do
    link = create(:navigation_link)

    expect { link.update_column(:location, "sidebar") }.to raise_error(ActiveRecord::StatementInvalid, /navigation_links_location_check/)
  end
end
