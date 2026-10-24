require "rails_helper"

RSpec.describe "Public layout", type: :request do
  it "starts dark with a skip link, main landmark, navigation and footer" do
    get root_path

    html = Nokogiri::HTML(response.body)
    expect(html.at("html")["lang"]).to eq("en-NZ")
    expect(html.at("html")["data-theme"]).to eq("nodeva-dark")

    first_link = html.at("body a")
    expect(first_link.text.strip).to eq("Skip to content")
    expect(first_link["href"]).to eq("#main")

    expect(html.at("main#main")).to be_present
    expect(html.at('nav[aria-label="Primary"] a[aria-current="page"]').text).to eq("Home")
    expect(html.at("footer").text).to include("Digital products. Built to perform.")
  end

  it "uses the light theme when the theme cookie says light" do
    cookies[:theme] = "light"

    get root_path

    expect(Nokogiri::HTML(response.body).at("html")["data-theme"]).to eq("nodeva-light")
  end

  it "ignores unknown theme cookie values" do
    [ "evil", '"><script>alert(1)</script>' ].each do |value|
      cookies[:theme] = value

      get root_path

      expect(Nokogiri::HTML(response.body).at("html")["data-theme"]).to eq("nodeva-dark")
      expect(response.body).not_to include("<script>alert(1)</script>")
    end
  end
end
