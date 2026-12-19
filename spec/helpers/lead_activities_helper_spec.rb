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

  it "names who a lead was assigned to, reassigned from and unassigned from" do
    sam = { "id" => SecureRandom.uuid, "name" => "Sam Staff" }
    alex = { "id" => SecureRandom.uuid, "name" => "Alex Staff" }
    metadata = ->(from, to) { { "from_id" => from&.dig("id"), "from_name" => from&.dig("name"), "to_id" => to&.dig("id"), "to_name" => to&.dig("name") } }

    expect(item(kind: "assignment", body: nil, actor: world.admin, metadata: metadata.(nil, sam)))
      .to eq(icon: "users", title: "Assigned to Sam Staff", meta: "Avery Admin", time: time, body: nil)
    expect(item(kind: "assignment", body: nil, metadata: metadata.(sam, alex))).to include(icon: "users", title: "Reassigned from Sam Staff to Alex Staff")
    expect(item(kind: "assignment", body: nil, metadata: metadata.(alex, nil))).to include(icon: "users", title: "Unassigned from Alex Staff")
  end

  it "names the organisation a lead was converted to" do
    expect(item(kind: "conversion", body: nil, actor: world.admin, metadata: { "client_organization_name" => "Harbour Clinics" }))
      .to eq(icon: "building", title: "Converted to Harbour Clinics", meta: "Avery Admin", time: time, body: nil)
  end

  it "falls back to the kind for other entries, and to System without an actor" do
    expect(item(kind: "system", body: nil, actor: nil)).to include(icon: "info", title: "System", meta: "System")
    expect(item(kind: "call", body: "Left a message.")).to include(icon: "info", title: "Call", body: "Left a message.")
  end
end
