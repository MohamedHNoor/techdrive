require "rails_helper"

RSpec.describe LeadActivitiesHelper, type: :helper do
  let(:time) { Time.zone.local(2026, 12, 10, 9, 30) }

  def item(**attributes) = helper.lead_activity_timeline_item(build(:lead_activity, occurred_at: time, **attributes))

  it "shows a note with its text and who added it" do
    expect(item(actor: world.staff_leads, body: "Called back."))
      .to eq(icon: "chat", title: "Note", meta: "Lee Leads", time: time, body: "Called back.")
  end

  it "names both stages of a move, with the reason for a move to Lost" do
    expect(item(kind: "stage_change", body: nil, actor: world.admin, metadata: { "from" => "new", "to" => "proposal_sent" }))
      .to eq(icon: "arrow-right", title: "Moved from New to Proposal sent", meta: "Avery Admin", time: time, body: nil)
    expect(item(kind: "stage_change", body: "No budget", metadata: { "from" => "negotiation", "to" => "lost" }))
      .to include(title: "Moved from Negotiation to Lost", body: "No budget")
  end

  it "shows archiving and restoring" do
    expect(item(kind: "system", body: nil, metadata: { "event" => "archived" })).to include(icon: "info", title: "Archived")
    expect(item(kind: "system", body: nil, metadata: { "event" => "restored" })).to include(icon: "info", title: "Restored")
  end

  it "falls back to the kind for other entries, and to System without an actor" do
    expect(item(kind: "system", body: nil, actor: nil)).to include(icon: "info", title: "System", meta: "System")
    expect(item(kind: "call", body: "Left a message.")).to include(icon: "info", title: "Call", body: "Left a message.")
  end
end
