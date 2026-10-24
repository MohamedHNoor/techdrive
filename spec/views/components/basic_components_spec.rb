require "rails_helper"

RSpec.describe "basic components", type: :view do
  def html
    Nokogiri::HTML.fragment(rendered)
  end

  describe "components/_button" do
    it "renders a <button> with the given type by default" do
      render "components/button", label: "Save", type: "submit"

      button = html.at("button")
      expect(button["type"]).to eq("submit")
      expect(button["class"].split).to include("btn", "btn-primary")
      expect(button.text.strip).to eq("Save")
      expect(html.at("a")).to be_nil
    end

    it "renders a link when given href" do
      render "components/button", label: "View", href: "/somewhere", variant: "outline", size: "sm"

      link = html.at("a")
      expect(link["href"]).to eq("/somewhere")
      expect(link["class"].split).to include("btn", "btn-outline", "btn-sm")
      expect(html.at("button")).to be_nil
    end

    it "adds a given class and passes other attributes through" do
      render "components/button", label: "Go", variant: "ghost", class: "w-full", data: { action: "x#y" }, aria: { label: "Go now" }

      button = html.at("button")
      expect(button["class"].split).to include("btn", "btn-ghost", "w-full")
      expect(button["data-action"]).to eq("x#y")
      expect(button["aria-label"]).to eq("Go now")
    end

    it "shows a decorative icon" do
      render "components/button", label: "Home", icon: "home"

      expect(html.at('button svg[aria-hidden="true"]')).to be_present
    end

    it "escapes the label" do
      render "components/button", label: "<b>x</b>"

      expect(rendered).to include("&lt;b&gt;x&lt;/b&gt;")
    end

    it "rejects an unknown variant or size" do
      expect { render "components/button", label: "x", variant: "loud" }.to raise_error(ActionView::Template::Error, /key not found/)
      expect { render "components/button", label: "x", size: "xl" }.to raise_error(ActionView::Template::Error, /key not found/)
    end
  end

  describe "components/_card" do
    it "renders a titled card around the block" do
      render("components/card", title: "Summary") { "Body text" }

      expect(html.at(".card h2").text).to eq("Summary")
      expect(html.at(".card-body").text).to include("Body text")
    end

    it "omits the heading without a title" do
      render("components/card") { "Body" }

      expect(html.at("h2")).to be_nil
    end
  end

  describe "components/_badge" do
    it "uses the variant class" do
      render "components/badge", label: "Beta", variant: "warning"

      badge = html.at("span.badge")
      expect(badge["class"]).to include("badge-warning")
      expect(badge.text).to eq("Beta")
    end
  end
end
