require "rails_helper"

RSpec.describe "components/_sidebar_nav", type: :view do
  it "renders headings and icon links, marking only the current item" do
    render "components/sidebar_nav", current: "Leads",
           groups: [ [ nil, [ [ "Dashboard", "/admin", "home" ], [ "Leads", "/admin/leads", "funnel" ] ] ],
                     [ "Finance", [ [ "Invoices", "/admin/invoices", "receipt" ] ] ] ]

    html = Nokogiri::HTML.fragment(rendered)
    expect(html.css(".sidebar-label").map(&:text)).to eq([ "Finance" ])

    links = html.css("a.sidebar-link")
    expect(links.map { |link| [ link.at(".sidebar-text").text, link["href"] ] })
      .to eq([ [ "Dashboard", "/admin" ], [ "Leads", "/admin/leads" ], [ "Invoices", "/admin/invoices" ] ])
    expect(links.map { |link| link.at('svg[aria-hidden="true"]') }).to all(be_present)
    expect(html.css('[aria-current="page"]').map { |link| link["title"] }).to eq([ "Leads" ])
  end

  it "shows an item without a path as a dimmed, tagged entry that is not a link" do
    render "components/sidebar_nav", current: "Projects",
           groups: [ [ nil, [ [ "Dashboard", "/admin", "home" ], [ "Projects", nil, "folder" ] ] ] ]

    html = Nokogiri::HTML.fragment(rendered)
    soon = html.at("span.sidebar-link.is-soon")
    expect(soon.text.squish).to eq("Projects Soon")
    expect(soon["title"]).to eq("Projects (coming soon)")
    expect(soon.at('svg[aria-hidden="true"]')).to be_present
    expect(html.css("a").map(&:text).map(&:squish)).to eq([ "Dashboard" ])
    expect(html.at("[aria-current]")).to be_nil
  end
end
