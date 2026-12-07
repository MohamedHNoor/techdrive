require "rails_helper"
require Rails.root.join("db/migrate/20261207020000_add_cookie_policy_page")

RSpec.describe AddCookiePolicyPage do
  def migrate(direction = :up) = ActiveRecord::Migration.suppress_messages { described_class.new.migrate(direction) }
  def pages = Page.where(slug: %w[ privacy terms cookies ]).order(:slug).map { [ it.slug, it.title, it.status ] }

  it "adds the cookie policy as a draft and renames terms only where it keeps its original title" do
    create(:page, slug: "terms", title: "Terms and Conditions")
    create(:page, slug: "privacy", title: "Privacy Policy", status: "published")

    migrate

    expect(pages).to eq([ [ "cookies", "Cookie Policy", "draft" ], [ "privacy", "Privacy Policy", "published" ],
                          [ "terms", "Terms of Service", "draft" ] ])
    expect(Page.find_by!(slug: "cookies")).to be_system
  end

  it "leaves an edited terms title and an existing cookie page alone" do
    create(:page, slug: "terms", title: "Our terms")
    create(:page, slug: "cookies", title: "Cookies at TechDrive", status: "published")

    migrate

    expect(pages).to eq([ [ "cookies", "Cookies at TechDrive", "published" ], [ "terms", "Our terms", "draft" ] ])
  end

  it "reverses both when rolled back, but keeps a cookie page that was published or given sections" do
    create(:page, slug: "terms", title: "Terms and Conditions")
    migrate

    migrate(:down)
    expect(pages).to eq([ [ "terms", "Terms and Conditions", "draft" ] ])

    migrate
    create(:page_section, page: Page.find_by!(slug: "cookies"), heading: "What we set")
    migrate(:down)
    expect(pages).to eq([ [ "cookies", "Cookie Policy", "draft" ], [ "terms", "Terms and Conditions", "draft" ] ])
  end
end
