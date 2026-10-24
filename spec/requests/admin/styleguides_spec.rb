require "rails_helper"

RSpec.describe "Admin styleguide", type: :request do
  it "shows a section for every component in the admin layout" do
    get admin_styleguide_path

    expect(response).to have_http_status(:ok)
    html = Nokogiri::HTML(response.body)
    expect(html.css("h1").map(&:text)).to eq([ "Styleguide" ])
    expect(html.css("main section > h2").map(&:text)).to eq(
      [ "Buttons", "Cards", "Badges", "Status badges", "Alerts", "Breadcrumbs", "Dropdown",
        "Sidebar navigation", "Empty state", "Loading" ]
    )
    expect(html.css('nav[aria-label="Components"] a').map { |a| a["href"] })
      .to eq(html.css("main section").map { |section| "##{section["id"]}" })
    expect(html.at("aside#app-sidebar a.sidebar-link[aria-current='page']")["title"]).to eq("Dashboard")
  end
end
