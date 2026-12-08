require "rails_helper"

RSpec.describe OrganizationMembership do
  it "accepts the owner and collaborator roles" do
    expect(build(:organization_membership, role: "owner")).to be_valid
    expect(build(:organization_membership, role: "collaborator")).to be_valid
  end

  it "rejects any other role, in the model and the database" do
    expect(build(:organization_membership, role: "admin")).not_to be_valid

    membership = create(:organization_membership)
    expect { membership.update_column(:role, "admin") }.to raise_error(ActiveRecord::StatementInvalid, /role_check/)
  end

  it "allows one membership per user and organisation" do
    existing = create(:organization_membership)

    duplicate = build(:organization_membership, user: existing.user, client_organization: existing.client_organization)

    expect(duplicate).not_to be_valid
    expect { duplicate.save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "records who sent the invitation, when known" do
    expect(create(:organization_membership).invited_by).to be_nil

    inviter = create(:user, :staff)
    expect(create(:organization_membership, invited_by: inviter).reload.invited_by).to eq(inviter)
  end

  it "lets one user belong to several organisations" do
    existing = create(:organization_membership)

    expect(build(:organization_membership, user: existing.user)).to be_valid
  end

  describe "flags" do
    it "stores both flags for owners, whatever was set (A-05)" do
      owner = create(:organization_membership, role: "owner", billing_contact: false, approver: false)

      expect(owner).to be_billing_contact.and(be_approver)
      expect(owner.reload.read_attribute(:billing_contact)).to be(true)
      expect(owner.read_attribute(:approver)).to be(true)
    end

    it "still gives both flags to an owner row saved before the rule" do
      owner = create(:organization_membership, role: "owner")
      owner.update_columns(billing_contact: false, approver: false)

      expect(owner.reload).to be_billing_contact.and(be_approver)
    end

    it "uses the stored flags for collaborators" do
      collaborator = create(:organization_membership, role: "collaborator", billing_contact: true)

      expect(collaborator.reload).to be_billing_contact
      expect(collaborator).not_to be_approver
    end

    it "applies the flags set alongside a demotion" do
      membership = create(:organization_membership, role: "owner")

      membership.update!(role: "collaborator", billing_contact: false, approver: true)

      expect(membership.reload).to have_attributes(billing_contact: false, approver: true)
      expect(membership).not_to be_billing_contact
    end
  end

  it "cannot be given to a staff member (ADR-024)" do
    staff = create(:user, :staff)

    membership = build(:organization_membership, user: staff)

    expect(membership).not_to be_valid
    expect(membership.errors[:user]).to be_present
  end
end

RSpec.describe OrganizationMembership, "and staff memberships (ADR-024)" do
  it "sees a staff membership saved after the user was loaded" do
    user = create(:user)
    user.staff_membership
    create(:staff_membership, user: User.find(user.id))

    expect(build(:organization_membership, user: user)).not_to be_valid
  end

  it "locks the user row before checking" do
    user = create(:user)
    statements = []
    collector = ->(*, payload) { statements << payload[:sql] }

    ActiveSupport::Notifications.subscribed(collector, "sql.active_record") { create(:organization_membership, user: user) }

    lock = statements.index { it.match?(/FROM "users".*FOR UPDATE/m) }
    check = statements.index { it.include?(%(FROM "staff_memberships")) }
    expect(lock).to be < check
  end
end
