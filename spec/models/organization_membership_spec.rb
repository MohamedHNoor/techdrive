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

  it "lets one user belong to several organisations" do
    existing = create(:organization_membership)

    expect(build(:organization_membership, user: existing.user)).to be_valid
  end

  describe "flags" do
    it "gives owners both flags without storing them" do
      owner = create(:organization_membership, role: "owner")

      expect(owner).to be_billing_contact.and(be_approver)
      expect(owner.read_attribute(:billing_contact)).to be(false)
    end

    it "uses the stored flags for collaborators" do
      collaborator = build(:organization_membership, role: "collaborator", billing_contact: true)

      expect(collaborator).to be_billing_contact
      expect(collaborator).not_to be_approver
    end
  end

  it "cannot be given to a staff member (ADR-024)" do
    staff = create(:user, :staff)

    membership = build(:organization_membership, user: staff)

    expect(membership).not_to be_valid
    expect(membership.errors[:user]).to be_present
  end
end
