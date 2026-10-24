require "rails_helper"

RSpec.describe "layouts/shared/_flash", type: :view do
  def html
    Nokogiri::HTML.fragment(rendered)
  end

  it "renders a self-dismissing notice as a status and a persistent alert as an alert" do
    flash[:notice] = "Saved"
    flash[:alert] = "Something went wrong"

    render

    notice = html.at('[role="status"]')
    expect(notice.text.strip).to eq("Saved")
    expect(notice["data-controller"]).to eq("toast")
    expect(notice["data-toast-delay-value"]).to eq("5000")

    alert = html.at('[role="alert"]')
    expect(alert.text.strip).to eq("Something went wrong")
    expect(alert["data-controller"]).to eq("toast")
    expect(alert["data-toast-delay-value"]).to be_nil
  end

  it "gives every toast a Dismiss button" do
    flash[:notice] = "Saved"
    flash[:alert] = "Oops"

    render

    expect(html.css('button[aria-label="Dismiss"][data-action="toast#dismiss"]').size).to eq(2)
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
