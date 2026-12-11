require "rails_helper"

RSpec.describe User do
  describe "email address" do
    it "is stripped and lowercased" do
      user = build(:user, email_address: "  Ana@Example.TEST ")

      expect(user.email_address).to eq("ana@example.test")
    end

    it "must look like an email address" do
      expect(build(:user, email_address: "not-an-email")).not_to be_valid
    end

    it "is unique regardless of case" do
      create(:user, email_address: "ana@example.test")

      duplicate = build(:user, email_address: "ANA@example.test")

      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:email_address]).to include("has already been taken")
    end

    it "is unique at the database level regardless of case" do
      create(:user, email_address: "ana@example.test")
      duplicate = build(:user)
      duplicate.save!
      expect { duplicate.update_column(:email_address, "ANA@example.test") }.to raise_error(ActiveRecord::RecordNotUnique)
    end
  end

  it "requires a name" do
    expect(build(:user, name: "")).not_to be_valid
  end

  it "defaults the time zone to Pacific/Auckland" do
    expect(User.new.time_zone).to eq("Pacific/Auckland")
  end

  it "rejects an unknown time zone" do
    expect(build(:user, time_zone: "Mars/Olympus")).not_to be_valid
  end

  describe "password" do
    it "rejects fewer than #{User::MINIMUM_PASSWORD_LENGTH} characters" do
      expect(build(:user, password: "a" * 7)).not_to be_valid
    end

    it "accepts #{User::MINIMUM_PASSWORD_LENGTH} characters" do
      expect(build(:user, password: "a" * 8)).to be_valid
    end

    it "is not required when updating other attributes" do
      user = User.find(create(:user).id)

      expect(user.update(name: "New Name")).to be(true)
    end
  end
end

RSpec.describe User, "role helpers" do
  it "treats a user without a staff membership as neither staff nor admin" do
    user = create(:user)

    expect(user).not_to be_staff
    expect(user).not_to be_admin
  end

  it "recognises active staff" do
    user = create(:user, :staff)

    expect(user).to be_staff
    expect(user).not_to be_admin
  end

  it "recognises active administrators" do
    user = create(:user, :admin)

    expect(user).to be_staff
    expect(user).to be_admin
  end

  it "grants nothing to a deactivated user" do
    user = create(:user, :admin, :deactivated)

    expect(user).not_to be_staff
    expect(user).not_to be_admin
  end

  it "grants nothing for a deactivated membership" do
    user = create(:user, :admin)
    user.staff_membership.update!(deactivated_at: Time.current)

    expect(user).not_to be_staff
    expect(user).not_to be_admin
  end

  it "scopes active users" do
    active = create(:user)
    create(:user, :deactivated)

    expect(User.active).to contain_exactly(active)
  end
end

RSpec.describe User, "#deactivate!" do
  let(:admin) { create(:user, :admin) }
  let(:user) { create(:user) }

  it "ends every session and records who deactivated the user" do
    freeze_time
    create_list(:session, 2, user: user)

    user.deactivate!(by: admin)

    expect(user.reload).to be_deactivated
    expect(user.deactivated_at).to eq(Time.current)
    expect(user.sessions).to be_empty
    expect(AuditLog.last).to have_attributes(action: "user.deactivated", actor: admin, auditable: user)
  end

  it "does nothing the second time" do
    user.deactivate!(by: admin)

    expect { user.deactivate!(by: admin) }.not_to change(AuditLog, :count)
  end
end

RSpec.describe User, "#reset_password" do
  let(:user) { create(:user) }

  it "sets the password, ends every session and records the reset" do
    create_list(:session, 2, user: user)

    expect(user.reset_password(password: "new-password-123", password_confirmation: "new-password-123")).to be(true)

    expect(user.reload.authenticate("new-password-123")).to be_truthy
    expect(user.sessions).to be_empty
    expect(AuditLog.last).to have_attributes(action: "password.reset", actor: user, auditable: user)
  end

  it "returns false and changes nothing for an invalid password" do
    create(:session, user: user)

    expect(user.reset_password(password: "short", password_confirmation: "short")).to be(false)

    expect(User.find(user.id).authenticate("correct-horse-battery")).to be_truthy
    expect(user.sessions.count).to eq(1)
  end

  it "rolls the password back when the audit record cannot be written" do
    create(:session, user: user)
    allow(AuditLog).to receive(:record!).and_raise(ActiveRecord::RecordInvalid)

    expect { user.reset_password(password: "new-password-123", password_confirmation: "new-password-123") }
      .to raise_error(ActiveRecord::RecordInvalid)

    expect(User.find(user.id).authenticate("correct-horse-battery")).to be_truthy
    expect(user.sessions.count).to eq(1)
  end
end

RSpec.describe User, "client and capability helpers" do
  it "is active until deactivated" do
    expect(build(:user)).to be_active
    expect(build(:user, :deactivated)).not_to be_active
  end

  describe "#client?" do
    it "is true with an active organisation membership" do
      expect(create(:user, :client)).to be_client
    end

    it "is false without one, for a deactivated membership, or for a deactivated user" do
      expect(create(:user)).not_to be_client

      user = create(:user, :client)
      user.organization_memberships.first.update!(deactivated_at: Time.current)
      expect(user).not_to be_client

      expect(create(:user, :client, :deactivated)).not_to be_client
    end
  end

  describe "#staff_can?" do
    it "grants every flag to administrators" do
      admin = create(:user, :admin)

      expect(User::STAFF_FLAGS).to all(satisfy { admin.staff_can?(it) })
    end

    it "follows the membership flags for staff" do
      staff = create(:user, :staff)
      staff.staff_membership.update!(can_manage_leads: true)

      expect(staff.staff_can?(:manage_leads)).to be(true)
      expect(staff.staff_can?(:view_finance)).to be(false)
    end

    it "grants nothing to clients or deactivated staff" do
      expect(create(:user, :client).staff_can?(:manage_leads)).to be(false)

      staff = create(:user, :staff)
      staff.staff_membership.update!(can_manage_leads: true, deactivated_at: Time.current)
      expect(staff.staff_can?(:manage_leads)).to be(false)
    end

    it "rejects an unknown flag" do
      expect { create(:user, :admin).staff_can?(:delete_everything) }.to raise_error(ArgumentError)
    end
  end

  describe ".assignable and .lead_managers" do
    let!(:deactivated_user) { create(:user, :staff, :deactivated, name: "Dee Deactivated") }
    let!(:ended_membership) do
      create(:user, :staff, name: "Ena Ended").tap { it.staff_membership.update!(can_manage_leads: true, deactivated_at: Time.current) }
    end
    let!(:client) { create(:user, :client, name: "Cal Client") }

    before { [ world.admin, world.staff_leads, world.staff_sam ] }

    it "assigns to active staff with an active membership, the administrator included, by name" do
      expect(User.assignable).to eq([ world.admin, world.staff_leads, world.staff_sam ])
    end

    it "tells lead managers apart exactly as staff_can?(:manage_leads) does" do
      expect(User.lead_managers).to contain_exactly(world.admin, world.staff_leads)
      expect(User.lead_managers).to match_array(User.all.select { it.staff_can?(:manage_leads) })
    end
  end

  describe "#organization_membership_for" do
    let(:user) { create(:user, :client) }
    let(:membership) { user.organization_memberships.first }

    it "returns the active membership for that organisation" do
      expect(user.organization_membership_for(membership.client_organization)).to eq(membership)
    end

    it "returns nil for another organisation, a deactivated membership or a deactivated user" do
      expect(user.organization_membership_for(create(:client_organization))).to be_nil

      membership.update!(deactivated_at: Time.current)
      expect(user.organization_membership_for(membership.client_organization)).to be_nil
    end

    it "returns nil once the user is deactivated" do
      user.update!(deactivated_at: Time.current)

      expect(user.organization_membership_for(membership.client_organization)).to be_nil
    end
  end

  it "lists only active organisation memberships" do
    user = create(:user, :client)
    inactive = create(:organization_membership, user: user, deactivated_at: Time.current)

    expect(user.active_organization_memberships).not_to include(inactive)
    expect(user.active_organization_memberships.count).to eq(1)
  end
end

RSpec.describe User, "#reset_password for a pending invitation" do
  it "marks the invitation accepted" do
    freeze_time
    user = create(:user, :invited)

    user.reset_password(password: "new-password-123", password_confirmation: "new-password-123")

    expect(user.reload.invitation_accepted_at).to eq(Time.current)
  end

  it "keeps an earlier acceptance time" do
    user = create(:user, invitation_accepted_at: 3.days.ago.round)

    expect { user.reset_password(password: "new-password-123", password_confirmation: "new-password-123") }
      .not_to change { user.reload.invitation_accepted_at }
  end
end

RSpec.describe User, "invitation token" do
  let(:user) { create(:user, :invited) }

  it "finds the user within #{User::INVITATION_LIFETIME.inspect}" do
    token = user.generate_token_for(:invitation)

    travel User::INVITATION_LIFETIME - 1.minute

    expect(User.find_by_token_for(:invitation, token)).to eq(user)
  end

  it "expires after #{User::INVITATION_LIFETIME.inspect}" do
    token = user.generate_token_for(:invitation)

    travel User::INVITATION_LIFETIME + 1.minute

    expect(User.find_by_token_for(:invitation, token)).to be_nil
  end

  it "stops working once the invitation is accepted" do
    token = user.generate_token_for(:invitation)

    user.accept_invitation(password: "new-password-123", password_confirmation: "new-password-123")

    expect(User.find_by_token_for(:invitation, token)).to be_nil
  end

  it "stops working when the invitation is sent again" do
    token = user.generate_token_for(:invitation)

    travel 1.minute
    user.update!(invitation_sent_at: Time.current)

    expect(User.find_by_token_for(:invitation, token)).to be_nil
    expect(User.find_by_token_for(:invitation, user.generate_token_for(:invitation))).to eq(user)
  end

  it "still works after the user is reloaded from the database" do
    token = user.generate_token_for(:invitation)

    expect(User.find_by_token_for(:invitation, token)).to eq(User.find(user.id))
    expect(User.find_by_token_for(:invitation, User.find(user.id).generate_token_for(:invitation))).to eq(user)
  end
end

RSpec.describe User, "#accept_invitation" do
  # Loaded fresh, as the controller does, so no password is held in memory.
  let(:user) { User.find(create(:user, :invited).id) }

  it "sets the password and acceptance time and records the acceptance" do
    freeze_time

    expect(user.accept_invitation(password: "new-password-123", password_confirmation: "new-password-123")).to be(true)

    expect(user.reload.authenticate("new-password-123")).to be_truthy
    expect(user.invitation_accepted_at).to eq(Time.current)
    expect(AuditLog.last).to have_attributes(action: "user.invitation_accepted", actor: user, auditable: user)
  end

  it "rejects a blank password" do
    expect(user.accept_invitation(password: "", password_confirmation: "")).to be(false)

    expect(user.errors[:password]).to include("can't be blank")
    expect(User.find(user.id).invitation_accepted_at).to be_nil
  end

  it "rejects a mismatched confirmation" do
    expect(user.accept_invitation(password: "new-password-123", password_confirmation: "other-password-123")).to be(false)

    expect(user.errors[:password_confirmation]).to be_present
    expect(AuditLog.where(action: "user.invitation_accepted")).to be_empty
  end
end

RSpec.describe User, "#reactivate!" do
  let(:admin) { create(:user, :admin) }
  let(:user) { create(:user, :deactivated) }

  it "clears the deactivation and records who reactivated the user" do
    user.reactivate!(by: admin)

    expect(user.reload).to be_active
    expect(AuditLog.last).to have_attributes(action: "user.reactivated", actor: admin, auditable: user)
  end

  it "kills a pending invitation's old link so a new one has to be sent" do
    invitee = create(:user, :invited)
    token = invitee.generate_token_for(:invitation)
    invitee.deactivate!(by: admin)

    invitee.reactivate!(by: admin)

    expect(User.find_by_token_for(:invitation, token)).to be_nil
    expect(invitee.reload).to be_invitation_pending
  end

  it "keeps the sent time of an accepted invitation" do
    sent_at = user.invitation_sent_at

    user.reactivate!(by: admin)

    expect(user.reload.invitation_sent_at).to eq(sent_at)
  end

  it "does nothing for an active user" do
    user.reactivate!(by: admin)

    expect { user.reactivate!(by: admin) }.not_to change(AuditLog, :count)
  end
end

RSpec.describe User, "#account_status" do
  it "is invited until the invitation is accepted" do
    expect(build(:user, :invited).account_status).to eq("invited")
  end

  it "is active once accepted" do
    expect(build(:user).account_status).to eq("active")
  end

  it "is deactivated when deactivated, even before acceptance" do
    expect(build(:user, :invited, :deactivated).account_status).to eq("deactivated")
  end
end

RSpec.describe User, "#client?" do
  it "asks the database once per instance and again after reload" do
    user = create(:user, :client)
    queries = []
    counter = ->(*, payload) { queries << payload[:sql] if payload[:sql].include?("organization_memberships") }

    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") do
      2.times { user.client? }
      user.reload
      user.client?
    end

    expect(queries.size).to eq(2)
  end
end

RSpec.describe User, "email lookups" do
  it "can use an index on email_address" do
    plan = User.transaction do
      User.connection.execute("SET LOCAL enable_seqscan = off")
      User.connection.select_values("EXPLAIN #{User.where(email_address: 'ana@example.test').to_sql}").join("\n")
    end

    expect(plan).to include("index_users_on_email_address")
  end
end

RSpec.describe User, "#change_password" do
  let(:user) { create(:user) }
  let!(:current) { create(:session, user: user) }
  let!(:other) { create(:session, user: user) }

  def change(current_password, password = "brand-new-password", confirmation = password)
    User.find(user.id).tap { @result = it.change_password(current_password:, password:, password_confirmation: confirmation, keep: current) }
  end

  it "changes the password, ends the other sessions and records it" do
    change("correct-horse-battery")

    expect(@result).to be(true)
    expect(user.reload.authenticate("brand-new-password")).to be_truthy
    expect(user.sessions).to contain_exactly(current)
    expect(AuditLog.last).to have_attributes(action: "password.changed", actor: user, metadata: { "sessions_ended" => 1 })
  end

  it "refuses a wrong current password" do
    changed = change("wrong-password")

    expect(@result).to be(false)
    expect(changed.errors[:current_password]).to eq([ "is incorrect" ])
    expect(user.reload.authenticate("correct-horse-battery")).to be_truthy
    expect(user.sessions.count).to eq(2)
  end

  it "refuses a blank or mismatched new password and changes nothing" do
    change("correct-horse-battery", "")
    expect(@result).to be(false)
    change("correct-horse-battery", "brand-new-password", "other-password-1")
    expect(@result).to be(false)

    expect(user.reload.authenticate("correct-horse-battery")).to be_truthy
    expect(user.sessions.count).to eq(2)
    expect(AuditLog.where(action: "password.changed")).to be_empty
  end
end
