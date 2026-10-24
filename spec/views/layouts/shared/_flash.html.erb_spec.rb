require "rails_helper"

RSpec.describe "layouts/shared/_flash", type: :view do
  it "renders a notice as a status and an alert as an alert" do
    flash[:notice] = "Saved"
    flash[:alert] = "Something went wrong"

    render

    html = Nokogiri::HTML.fragment(rendered)
    expect(html.at('[role="status"]').text.strip).to eq("Saved")
    expect(html.at('[role="alert"]').text.strip).to eq("Something went wrong")
  end

  it "escapes HTML in messages" do
    flash[:notice] = "<b>bold</b>"

    render

    expect(rendered).to include("&lt;b&gt;bold&lt;/b&gt;")
    expect(rendered).not_to include("<b>bold</b>")
  end

  it "renders nothing without messages" do
    render

    expect(rendered.strip).to be_empty
  end
end
