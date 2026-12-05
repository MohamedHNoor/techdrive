require "rails_helper"
require Rails.root.join("db/migrate/20261205000000_replace_old_header_links")

RSpec.describe ReplaceOldHeaderLinks do
  def migrate = ActiveRecord::Migration.suppress_messages { described_class.new.migrate(:up) }
  def header = NavigationLink.where(location: "header").ordered.map { [ it.label, it.url, it.status ] }

  it "deletes the old design's header links and adds the design's four when none are left" do
    { "Home" => "/", "Services" => "/services", "About" => "/about", "Process" => "/process", "Pricing" => "/pricing",
      "Contact" => "/contact" }.each { |label, url| create(:navigation_link, label:, url:, status: "published") }
    create(:navigation_link, label: "Websites", url: "/services/business-websites")
    create(:navigation_link, label: "Our team", url: "/about#team", status: "published")

    migrate

    expect(header).to eq([ [ "How we work", "/#how", "published" ], [ "Services", "/#services", "published" ],
                           [ "Client portal", "/#portal", "published" ], [ "Contact", "/#contact", "published" ] ])
  end

  it "keeps links to anything else, and then adds nothing" do
    create(:navigation_link, label: "Services", url: "/services", status: "published")
    create(:navigation_link, label: "Privacy", url: "/privacy", status: "published")
    create(:navigation_link, label: "How we work", url: "/#how", status: "published")
    create(:navigation_link, label: "Blog", url: "https://blog.example.test/about")

    migrate

    expect(header).to eq([ [ "Privacy", "/privacy", "published" ], [ "How we work", "/#how", "published" ],
                           [ "Blog", "https://blog.example.test/about", "draft" ] ])
  end

  it "leaves an empty header with the design's links" do
    migrate

    expect(header.map(&:first)).to eq([ "How we work", "Services", "Client portal", "Contact" ])
  end
end
