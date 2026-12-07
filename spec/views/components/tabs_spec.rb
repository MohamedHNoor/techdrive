require "rails_helper"

RSpec.describe "components/_tabs", type: :view do
  def html = Nokogiri::HTML.fragment(rendered)

  it "renders the tabs as links in a labelled nav, marking only the current one" do
    render "components/tabs", label: "Client sections", current: "Contacts",
                              items: [ [ "Profile", "/clients/1" ], [ "Contacts", "/clients/1/contacts" ] ]

    nav = html.at("nav[aria-label='Client sections']")
    links = nav.css(".tabs a.tab")
    expect(links.map { [ it.text, it["href"] ] }).to eq([ [ "Profile", "/clients/1" ], [ "Contacts", "/clients/1/contacts" ] ])
    expect(nav.css("[aria-current=page]").map(&:text)).to eq([ "Contacts" ])
    expect(links.last["class"]).to include("tab-active")
    expect(links.first["class"]).not_to include("tab-active")
    expect(nav.css("[role]")).to be_empty
  end

  it "escapes the labels" do
    render "components/tabs", label: "Sections", current: nil, items: [ [ "<b>Bold</b>", "/x" ] ]

    expect(rendered).to include("&lt;b&gt;Bold&lt;/b&gt;")
    expect(html.css("b")).to be_empty
  end
end
