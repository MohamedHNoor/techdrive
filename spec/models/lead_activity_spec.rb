require "rails_helper"

RSpec.describe LeadActivity do
  def errors_on(activity, attribute) = activity.tap(&:validate).errors[attribute]

  it "stores a note with its lead, actor and time" do
    freeze_time do
      activity = create(:lead_activity, body: "  Sent the brochure.  ")

      expect(activity.reload).to have_attributes(kind: "note", body: "Sent the brochure.", occurred_at: Time.current,
                                                 metadata: {})
      expect(activity.lead.lead_activities).to eq([ activity ])
    end
  end

  it "removes NUL characters from a body, which Postgres refuses" do
    expect(build(:lead_activity, body: "Called\u0000 back.").body).to eq("Called back.")
    expect(build(:lead_activity, body: " \u0000 ").body).to be_nil
    expect(errors_on(build(:lead_activity, body: "\u0000"), :body)).to include("can't be blank")
  end

  it "needs a body of at most 5,000 characters on a note" do
    expect(errors_on(build(:lead_activity, body: " \n "), :body)).to include("can't be blank")
    expect(errors_on(build(:lead_activity, body: "a" * 5_001), :body)).to include("is too long (maximum is 5000 characters)")
    expect(build(:lead_activity, body: "a" * 5_000)).to be_valid
  end

  it "allows a system entry without an actor or a body" do
    expect(build(:lead_activity, kind: "system", actor: nil, body: nil)).to be_valid
  end

  it "needs a lead, a time and a known kind" do
    expect(errors_on(build(:lead_activity, lead: nil), :lead)).to include("must exist")
    expect(errors_on(build(:lead_activity, occurred_at: nil), :occurred_at)).to include("can't be blank")
    expect(errors_on(build(:lead_activity, kind: "fax"), :kind)).to include("is not included in the list")
  end

  it "knows every kind in docs/database-schema.md" do
    expect(described_class.kinds.keys)
      .to eq(%w[ note call email meeting stage_change assignment proposal conversion system ])
  end

  it "orders newest first, by when it happened and then when it was recorded" do
    lead = create(:lead)
    oldest = create(:lead_activity, lead: lead, occurred_at: 2.hours.ago)
    newest = create(:lead_activity, lead: lead, occurred_at: 1.hour.ago, created_at: 2.minutes.ago)
    same_time_later = create(:lead_activity, lead: lead, occurred_at: newest.occurred_at, created_at: 1.minute.ago)

    expect(lead.lead_activities.newest_first).to eq([ same_time_later, newest, oldest ])
  end

  it "is a lead's timeline, newest first, with each actor loaded" do
    lead = create(:lead)
    older = create(:lead_activity, lead: lead, occurred_at: 1.hour.ago)
    newer = create(:lead_activity, lead: lead, actor: nil, kind: "system", body: nil)
    create(:lead_activity)

    timeline = lead.activity_timeline.to_a

    expect(timeline).to eq([ newer, older ])
    expect(timeline).to all(satisfy { it.association(:actor).loaded? })
  end

  it "refuses an unknown kind in the database" do
    activity = create(:lead_activity)

    expect { activity.update_column(:kind, "fax") }.to raise_error(ActiveRecord::StatementInvalid, /lead_activities_kind_check/)
  end
end
