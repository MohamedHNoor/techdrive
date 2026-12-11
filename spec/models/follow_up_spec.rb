require "rails_helper"

RSpec.describe FollowUp do
  let(:lead) { create(:lead, contact_name: "Priya Patel") }

  describe "validation" do
    it "is valid from the factory" do
      expect(build(:follow_up)).to be_valid
    end

    it "requires a due time" do
      follow_up = build(:follow_up, due_at: nil)

      expect(follow_up).not_to be_valid
      expect(follow_up.errors.full_messages).to eq([ "Due can't be blank" ])
    end

    it "requires someone to do it" do
      follow_up = build(:follow_up, assigned_to: nil)

      expect(follow_up).not_to be_valid
      expect(follow_up.errors.full_messages).to eq([ "Assignee can't be blank" ])
    end

    it "treats a value that isn't a time as blank" do
      expect(build(:follow_up, due_at: "not a time").tap(&:validate).errors[:due_at]).to eq([ "can't be blank" ])
    end

    it "treats an infinite due time as blank, which the database would otherwise cast to a Float" do
      %w[ infinity -infinity ].each do |value|
        follow_up = build(:follow_up, due_at: value)

        expect(follow_up.due_at).to be_nil, value
        expect(follow_up.tap(&:validate).errors[:due_at]).to eq([ "can't be blank" ]), value
      end
    end

    it "refuses a due time before the year 1 or from the year 10000, before it reaches the database" do
      [ "10000-01-01T00:00", "275760-09-13T00:00", "0000-12-31T23:59", "-4714-01-01T00:00", "-99999-01-01T00:00" ].each do |value|
        follow_up = build(:follow_up, due_at: value)

        expect(follow_up.tap(&:validate).errors[:due_at]).to eq([ "must be a real date and time" ]), value
      end
    end

    it "saves the first and last due times the form allows" do
      [ "0001-01-01T00:00", "9999-12-31T23:59" ].each do |value|
        expect(create(:follow_up, due_at: value).reload.due_at).to eq(Time.zone.parse(value))
      end
    end

    it "allows a due time in the past" do
      expect(build(:follow_up, due_at: 1.day.ago)).to be_valid
    end

    it "keeps the note optional, trims it, removes NUL characters and limits its length" do
      expect(build(:follow_up, note: "  \0 ")).to have_attributes(note: nil)
      expect(build(:follow_up, note: " Call\0 back ")).to have_attributes(note: "Call back")
      expect(build(:follow_up, note: "a" * FollowUp::NOTE_LENGTH)).to be_valid
      expect(build(:follow_up, note: "a" * (FollowUp::NOTE_LENGTH + 1)).tap(&:validate).errors[:note])
        .to eq([ "is too long (maximum is 300 characters)" ])
    end

    it "refuses a new follow-up on an archived lead" do
      lead.archive!(by: world.admin)
      follow_up = build(:follow_up, lead: lead)

      expect(follow_up).not_to be_valid
      expect(follow_up.errors[:base]).to eq([ "Restore this lead before changing its follow-ups." ])
    end
  end

  describe "the assignee" do
    it "can be a lead manager or the lead's assignee" do
      lead.assign(world.staff_sam, by: world.admin)

      [ world.admin, world.staff_leads, world.staff_sam ].each do |user|
        expect(build(:follow_up, lead: lead, assigned_to: user)).to be_valid
      end
    end

    it "can't be someone who can't open the lead" do
      lead.assign(world.staff_sam, by: world.admin)

      [ world.staff_alex, create(:user, :client), create(:user, :staff, :deactivated), create(:user, :admin, :deactivated) ].each do |user|
        follow_up = build(:follow_up, lead: lead, assigned_to: user)

        expect(follow_up.tap(&:validate).errors[:assigned_to_id]).to eq([ "must be someone who can open this lead" ])
      end
    end

    it "is checked again when it changes, but not when access is lost later" do
      lead.assign(world.staff_sam, by: world.admin)
      follow_up = create(:follow_up, lead: lead, assigned_to: world.staff_sam)
      lead.assign(world.staff_alex, by: world.admin)

      expect(follow_up.reload.update(note: "Still Sam's")).to be(true)
      expect(follow_up.update(assigned_to: world.staff_finance)).to be(false)
      expect(follow_up.errors[:assigned_to_id]).to eq([ "must be someone who can open this lead" ])
    end
  end

  describe "scopes and state" do
    it "orders pending follow-ups soonest first and done ones most recently done first" do
      later = create(:follow_up, lead: lead, due_at: 2.days.from_now)
      sooner = create(:follow_up, lead: lead, due_at: 1.day.from_now)
      done_first = create(:follow_up, :done, lead: lead, completed_at: 2.hours.ago)
      done_last = create(:follow_up, :done, lead: lead, completed_at: 1.hour.ago)

      expect(lead.follow_ups.pending.soonest_first).to eq([ sooner, later ])
      expect(lead.follow_ups.done.recently_done_first).to eq([ done_last, done_first ])
    end

    it "is overdue while pending once its due time has come" do
      freeze_time do
        expect(build(:follow_up, due_at: 1.minute.from_now)).not_to be_overdue
        expect(build(:follow_up, due_at: Time.current)).to be_overdue
        expect(build(:follow_up, :done, due_at: 1.day.ago)).not_to be_overdue
        expect(build(:follow_up, due_at: 1.minute.from_now).overdue?(2.minutes.from_now)).to be(true)
      end
    end
  end

  describe "#complete" do
    let(:follow_up) { create(:follow_up, lead: lead, assigned_to: world.admin) }

    it "records who completed it and when, once" do
      freeze_time do
        expect(follow_up.complete(by: world.staff_leads)).to be(true)
        expect(follow_up.reload).to have_attributes(completed_at: Time.current, completed_by: world.staff_leads)
        expect(follow_up).to be_done
      end

      travel 1.hour
      expect { expect(follow_up.complete(by: world.admin)).to be(true) }.not_to change { follow_up.reload.attributes }
    end

    it "refuses an archived lead until it is restored" do
      follow_up
      lead.archive!(by: world.admin)

      expect(follow_up.complete(by: world.admin)).to be(false)
      expect(follow_up.errors[:base]).to eq([ "Restore this lead before changing its follow-ups." ])
      expect(follow_up.reload).not_to be_done
    end
  end

  describe "database checks" do
    let(:follow_up) { create(:follow_up, lead: lead) }

    it "refuses a completion time without who completed it" do
      expect { follow_up.update_columns(completed_at: Time.current) }
        .to raise_error(ActiveRecord::StatementInvalid, /follow_ups_completion_check/)
    end

    it "refuses who completed it without a completion time" do
      admin = world.admin
      expect { follow_up.update_columns(completed_by_id: admin.id) }
        .to raise_error(ActiveRecord::StatementInvalid, /follow_ups_completion_check/)
    end
  end
end
