require "rails_helper"
require Rails.root.join("db/migrate/20261207010000_point_header_contact_link_to_contact_page")

RSpec.describe PointHeaderContactLinkToContactPage do
  def migrate(direction = :up) = ActiveRecord::Migration.suppress_messages { described_class.new.migrate(direction) }
  def header = NavigationLink.where(location: "header").ordered.map { [ it.label, it.url, it.status ] }

  it "moves header links to /#contact, published or draft, to the enquiry form and leaves the rest alone" do
    create(:navigation_link, label: "How we work", url: "/#how", status: "published")
    create(:navigation_link, label: "Contact", url: "/#contact", status: "published")
    create(:navigation_link, label: "Talk to us", url: "/#contact", status: "draft")
    create(:navigation_link, label: "Email", url: "/#contact-us", status: "published")

    migrate

    expect(header).to eq([ [ "How we work", "/#how", "published" ], [ "Contact", "/contact", "published" ],
                           [ "Talk to us", "/contact", "draft" ], [ "Email", "/#contact-us", "published" ] ])
  end

  it "moves them back when rolled back" do
    create(:navigation_link, label: "Contact", url: "/#contact", status: "published")
    migrate

    migrate(:down)

    expect(header).to eq([ [ "Contact", "/#contact", "published" ] ])
  end
end
