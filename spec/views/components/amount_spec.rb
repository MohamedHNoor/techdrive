require "rails_helper"

RSpec.describe "components/_amount", type: :view do
  def html = Nokogiri::HTML.fragment(rendered)

  it "shows the amount with its code in mono tabular figures on one line" do
    render "components/amount", cents: 125_000, currency: "NZD"

    span = html.at("span")
    expect(span["class"].split).to contain_exactly("font-mono", "tabular-nums", "whitespace-nowrap")
    expect(span.text).to eq("NZD 1,250.00")
  end

  it "shows a negative amount with the sign before the code" do
    render "components/amount", cents: -20_000, currency: "USD"

    expect(html.at("span").text).to eq("-USD 200.00")
  end

  it "requires both locals" do
    expect { render "components/amount", cents: 100 }.to raise_error(ActionView::Template::Error, /currency/)
  end
end
