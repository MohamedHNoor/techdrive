require "rails_helper"

RSpec.describe StaffMembership do
  it "accepts the admin and staff roles" do
    expect(build(:staff_membership, role: "admin")).to be_valid
    expect(build(:staff_membership, role: "staff")).to be_valid
  end

  it "rejects any other role" do
    membership = build(:staff_membership, role: "owner")

    expect(membership).not_to be_valid
    expect(membership.errors[:role]).to be_present
  end

  it "rejects any other role at the database level" do
    membership = create(:staff_membership)

    expect { membership.update_column(:role, "owner") }.to raise_error(ActiveRecord::StatementInvalid, /role_check/)
  end

  it "defaults every capability flag to false" do
    membership = StaffMembership.new

    expect(membership.attributes.values_at(*User::STAFF_FLAGS.map { "can_#{it}" })).to all(be(false))
  end

  describe "finance flags" do
    it "requires view finance for manage finance" do
      membership = build(:staff_membership, can_manage_finance: true, can_view_finance: false)

      expect(membership).not_to be_valid
      expect(membership.errors[:can_manage_finance]).to be_present
    end

    it "allows manage finance with view finance" do
      expect(build(:staff_membership, can_manage_finance: true, can_view_finance: true)).to be_valid
    end

    it "is enforced by the database" do
      membership = create(:staff_membership)

      expect { membership.update_column(:can_manage_finance, true) }
        .to raise_error(ActiveRecord::StatementInvalid, /manage_finance_requires_view_finance/)
    end
  end

  it "cannot be given to a user with an active organisation membership (ADR-024)" do
    client = create(:user, :client)

    membership = build(:staff_membership, user: client)

    expect(membership).not_to be_valid
    expect(membership.errors[:user]).to be_present
  end

  it "can be given once the organisation membership is deactivated" do
    client = create(:user, :client)
    client.organization_memberships.first.update!(deactivated_at: Time.current)

    expect(build(:staff_membership, user: client.reload)).to be_valid
  end

  it "allows one membership per user" do
    existing = create(:staff_membership)

    expect(build(:staff_membership, user: existing.user)).not_to be_valid
  end

  it "stores a blank job title as nil" do
    expect(build(:staff_membership, job_title: "  ").job_title).to be_nil
    expect(build(:staff_membership, job_title: " Designer ").job_title).to eq("Designer")
  end

  describe "staff management context" do
    it "accepts each job role" do
      StaffMembership::ASSIGNABLE_ROLES.each do |role|
        expect(build(:staff_membership, role: role).valid?(:staff_management)).to be(true)
      end
    end

    it "refuses making someone the administrator" do
      membership = create(:staff_membership, role: "staff")
      membership.role = "admin"

      expect(membership.valid?(:staff_management)).to be(false)
      expect(membership.errors[:role]).to include("is not included in the list")
    end

    it "lets the administrator's own membership save other changes" do
      membership = create(:staff_membership, role: "admin")
      membership.job_title = "Founder"

      expect(membership.valid?(:staff_management)).to be(true)
    end
  end

  it "labels the roles for display" do
    expect(StaffMembership.new(role: "admin").role_label).to eq("Administrator")
    expect(StaffMembership.new(role: "customer_support").role_label).to eq("Customer support")
  end

  it "has role defaults for exactly the assignable roles, using known flags" do
    expect(StaffMembership::ROLE_DEFAULT_FLAGS.keys).to eq(StaffMembership::ASSIGNABLE_ROLES)
    expect(StaffMembership::ROLE_DEFAULT_FLAGS.values.flatten.map(&:to_sym)).to all(be_in(User::STAFF_FLAGS))
  end

  it "grants each newer flag through staff_can?" do
    user = create(:user, :staff)
    user.staff_membership.update!(can_approve_time: true)

    expect(user.staff_can?(:approve_time)).to be(true)
    expect(user.staff_can?(:view_reports)).to be(false)
  end
end

RSpec.describe StaffMembership, "and client memberships (ADR-024)" do
  it "sees a client membership saved after the user was loaded" do
    user = create(:user)
    user.organization_memberships.load
    create(:organization_membership, user: User.find(user.id))

    expect(build(:staff_membership, user: user)).not_to be_valid
  end

  it "locks the user row before checking" do
    user = create(:user)
    statements = []
    collector = ->(*, payload) { statements << payload[:sql] }

    ActiveSupport::Notifications.subscribed(collector, "sql.active_record") { create(:staff_membership, user: user) }

    lock = statements.index { it.match?(/FROM "users".*FOR UPDATE/m) }
    check = statements.index { it.include?(%(FROM "organization_memberships")) }
    expect(lock).to be < check
  end
end
