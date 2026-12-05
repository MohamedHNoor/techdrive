require "rails_helper"

RSpec.describe "feedback and navigation components", type: :view do
  def html
    Nokogiri::HTML.fragment(rendered)
  end

  describe "components/_alert" do
    it "announces errors with role=alert" do
      render "components/alert", message: "Payment failed", variant: "error", title: "Error"

      alert = html.at('[role="alert"]')
      expect(alert["class"]).to include("alert-error")
      expect(alert.text).to include("Error", "Payment failed")
      expect(alert.at('svg[aria-hidden="true"]')).to be_present
    end

    %w[ info success warning ].each do |variant|
      it "uses role=status for #{variant}" do
        render "components/alert", message: "Note", variant: variant

        expect(html.at('[role="status"]')["class"]).to include("alert-#{variant}")
        expect(html.at('[role="alert"]')).to be_nil
      end
    end
  end

  describe "components/_breadcrumbs" do
    it "links every item but the last, which is the current page" do
      render "components/breadcrumbs", items: [ [ "Home", "/" ], [ "Leads", "/leads" ], [ "Acme", "/leads/1" ] ]

      nav = html.at('nav[aria-label="Breadcrumb"]')
      expect(nav.css("ol > li").size).to eq(3)
      expect(nav.css("a").map { |a| [ a.text, a["href"] ] }).to eq([ [ "Home", "/" ], [ "Leads", "/leads" ] ])
      current = nav.at('[aria-current="page"]')
      expect(current.name).to eq("span")
      expect(current.text).to eq("Acme")
    end
  end

  describe "components/_empty_state" do
    it "shows the primary action when both action locals are given" do
      render "components/empty_state", icon: "inbox", title: "No enquiries yet", message: "They appear here.",
                                       action_label: "Add one", action_path: "/new"

      expect(html.at("h2").text).to eq("No enquiries yet")
      expect(html.at('a.btn-primary[href="/new"]').text.strip).to eq("Add one")
    end

    it "omits the action unless both locals are given" do
      render "components/empty_state", icon: "inbox", title: "Empty", message: "Nothing", action_label: "Add one"

      expect(html.at("a")).to be_nil
    end

    it "takes a heading level for use under a section heading" do
      render "components/empty_state", icon: "inbox", title: "Nothing here yet", message: "Soon.", heading_tag: :h3

      expect(html.at("h3").text).to eq("Nothing here yet")
      expect(html.at("h2")).to be_nil
    end
  end

  describe "components/_loading" do
    it "is a status with a screen-reader label and a hidden spinner" do
      render "components/loading", label: "Loading projects"

      status = html.at('[role="status"]')
      expect(status.at(".sr-only").text).to eq("Loading projects")
      expect(status.at('.loading[aria-hidden="true"]')).to be_present
    end
  end
end
