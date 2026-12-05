require "rails_helper"

RSpec.describe HomepageHelper, type: :helper do
  def stops(stage) = Nokogiri::HTML.fragment(helper.route_track(stage)).css(".lp-track-stop").map { it["class"].split - [ "lp-track-stop" ] }
  def lines(stage) = Nokogiri::HTML.fragment(helper.route_track(stage)).css(".lp-track-line").map { it["class"].include?("is-done") }

  describe "#route_track" do
    it "fills the stops before the current one and rings the current stop" do
      expect(stops(0)).to eq([ [ "is-now" ], [], [], [] ])
      expect(stops(2)).to eq([ [ "is-done" ], [ "is-done" ], [ "is-now" ], [] ])
      expect(lines(2)).to eq([ true, true, false ])
    end

    it "fills every stop and line once a project has launched" do
      expect(stops(3)).to eq([ [ "is-done" ] ] * 4)
      expect(lines(3)).to eq([ true, true, true ])
    end

    it "names the stage for screen readers" do
      track = Nokogiri::HTML.fragment(helper.route_track(1)).at(".lp-track")

      expect(track["role"]).to eq("img")
      expect(track["aria-label"]).to eq("Design, stage 2 of 4")
    end
  end

  describe "#service_icon_name" do
    it "picks an icon from the service's slug, with a fallback" do
      icons = %w[ business-websites e-commerce-development api-integrations client-portals-and-dashboards
                  website-maintenance-and-support saas-development something-else ].map { helper.service_icon_name(Service.new(slug: it)) }

      expect(icons).to eq(%w[ browser cart link layout lifebuoy code briefcase ])
    end

    it "only names icons the icon helper can draw" do
      expect(HomepageHelper::SERVICE_ICONS.values - IconHelper::ICONS.keys).to be_empty
    end
  end
end
