require "rails_helper"

RSpec.describe Session do
  describe "#expired?" do
    def session_for(user, created_at:, last_active_at:)
      create(:session, user: user, created_at: created_at, last_active_at: last_active_at)
    end

    it "keeps a non-admin session for 14 days of inactivity" do
      freeze_time
      session = session_for(create(:user, :staff), created_at: 15.days.ago, last_active_at: 14.days.ago)

      expect(session.expired?).to be(false)
      expect(session.expired?(1.second.from_now)).to be(true)
    end

    it "applies the 14-day limit to users without a staff membership" do
      freeze_time
      session = session_for(create(:user), created_at: 20.days.ago, last_active_at: 14.days.ago - 1.second)

      expect(session.expired?).to be(true)
    end

    it "keeps an admin session for 12 hours of inactivity" do
      freeze_time
      session = session_for(create(:user, :admin), created_at: 1.day.ago, last_active_at: 12.hours.ago)

      expect(session.expired?).to be(false)
      expect(session.expired?(1.second.from_now)).to be(true)
    end

    it "uses the 14-day limit for a former admin whose membership is deactivated" do
      freeze_time
      user = create(:user, :admin)
      user.staff_membership.update!(deactivated_at: Time.current)
      session = session_for(user, created_at: 1.day.ago, last_active_at: 13.hours.ago)

      expect(session.expired?).to be(false)
    end

    it "ends any session 30 days after it was created, however active" do
      freeze_time
      session = session_for(create(:user), created_at: 30.days.ago, last_active_at: Time.current)

      expect(session.expired?).to be(false)
      expect(session.expired?(1.second.from_now)).to be(true)
    end
  end

  describe "#record_activity" do
    it "writes last_active_at only when it is more than a minute old" do
      freeze_time
      session = create(:session, last_active_at: 1.minute.ago)

      session.record_activity
      expect(session.reload.last_active_at).to eq(1.minute.ago)

      travel 1.second
      session.record_activity
      expect(session.reload.last_active_at).to eq(Time.current)
    end
  end

  describe "#revoke!" do
    it "destroys the session and records why" do
      session = create(:session)

      session.revoke!(reason: "signed_out")

      expect(Session.exists?(session.id)).to be(false)
      expect(AuditLog.last).to have_attributes(action: "session.revoked", actor: session.user, auditable: session.user,
        metadata: { "session_id" => session.id, "reason" => "signed_out" })
    end
  end

  describe "MFA" do
    it "is required for administrators only" do
      expect(build(:session, user: create(:user, :admin))).to be_mfa_required
      expect(build(:session, user: create(:user, :staff))).not_to be_mfa_required
      expect(build(:session, user: create(:user, :client))).not_to be_mfa_required
    end

    it "is pending until verified" do
      session = build(:session, user: create(:user, :admin))

      expect(session).to be_mfa_pending
      session.mfa_verified_at = Time.current
      expect(session).not_to be_mfa_pending
    end

    it "binds a code's digest to its session" do
      first, second = create_list(:session, 2)

      expect(first.mfa_digest_for("123456")).to match(/\A\h{64}\z/)
      expect(first.mfa_digest_for("123456")).not_to eq(second.mfa_digest_for("123456"))
    end
  end
end
