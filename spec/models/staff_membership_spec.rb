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

    expect(membership.attributes.values_at("can_manage_leads", "can_manage_content", "can_view_finance", "can_manage_finance"))
      .to all(be(false))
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
end
