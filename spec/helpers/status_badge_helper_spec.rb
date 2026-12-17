require "rails_helper"

RSpec.describe StatusBadgeHelper, type: :helper do
  {
    "badge-ghost" => %w[ draft pending todo new queued inactive archived expired ],
    "badge-info" => %w[ in_progress contacted qualified proposal_sent negotiation sent under_review planning ],
    "badge-warning" => %w[ submitted awaiting_client awaiting_approval changes_requested overdue blocked on_hold quoted ],
    "badge-success" => %w[ approved completed paid accepted won active delivered ],
    "badge-error" => %w[ rejected lost failed voided cancelled bounced complained ],
    "badge-outline badge-info" => %w[ partially_paid partially_refunded ]
  }.each do |css, statuses|
    statuses.each do |status|
      it "maps #{status} to #{css}" do
        expect(helper.status_badge_class(status)).to eq(css)
      end
    end
  end

  it "maps every email delivery status" do
    EmailDelivery::STATUSES.each { |status| expect { helper.status_badge_class(status) }.not_to raise_error }
  end

  it "maps every lead stage" do
    Lead::STAGES.each { |stage| expect { helper.status_badge_class(stage) }.not_to raise_error }
  end

  it "maps every client organisation status" do
    ClientOrganization.statuses.each_key { |status| expect { helper.status_badge_class(status) }.not_to raise_error }
  end

  it "maps every proposal status" do
    Proposal.statuses.each_key { |status| expect { helper.status_badge_class(status) }.not_to raise_error }
  end

  it "accepts symbols" do
    expect(helper.status_badge_class(:won)).to eq("badge-success")
  end

  it "raises for an unmapped status" do
    expect { helper.status_badge_class("mystery") }.to raise_error(KeyError)
  end

  it "renders the humanised label with the group class" do
    badge = Nokogiri::HTML.fragment(helper.status_badge("in_progress")).at("span")

    expect(badge.text).to eq("In progress")
    expect(badge["class"]).to eq("badge badge-info")
  end
end
