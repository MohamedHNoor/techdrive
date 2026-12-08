require "rails_helper"

RSpec.describe Admin::OrganizationMembershipPolicy do
  subject { described_class }

  let(:managers) { [ world.admin, world.staff_leads ] }
  let(:refused) { [ world.staff_alex, world.staff_sam, world.staff_finance, world.staff_content, *world.clients ] }
  let(:active) { world.acme_collaborator.organization_memberships.sole }
  let(:pending) { create(:organization_membership, user: create(:user, :invited), client_organization: world.acme) }

  permissions :new?, :create?, :edit?, :update? do
    it "admits administrators and staff who can manage leads" do
      managers.each { expect(subject).to permit(it, OrganizationMembership) }
      refused.each { expect(subject).not_to permit(it, OrganizationMembership) }
    end

    it "refuses staff who can manage leads once deactivated" do
      world.staff_leads.update!(deactivated_at: Time.current)

      expect(subject).not_to permit(world.staff_leads, OrganizationMembership)
    end
  end

  permissions :resend_invitation? do
    it "allows a pending invitation for an active contact and account" do
      managers.each { expect(subject).to permit(it, pending) }
      refused.each { expect(subject).not_to permit(it, pending) }
    end

    it "refuses a contact who has accepted" do
      expect(subject).not_to permit(world.admin, active)
    end

    it "refuses a deactivated contact or account" do
      pending.update!(deactivated_at: Time.current)
      expect(subject).not_to permit(world.admin, pending)

      pending.update!(deactivated_at: nil)
      pending.user.update!(deactivated_at: Time.current)
      expect(subject).not_to permit(world.admin, pending)
    end
  end

  permissions :deactivate? do
    it "allows an active contact only" do
      managers.each { expect(subject).to permit(it, active) }
      refused.each { expect(subject).not_to permit(it, active) }

      active.update!(deactivated_at: Time.current)

      expect(subject).not_to permit(world.admin, active)
    end
  end

  permissions :reactivate? do
    it "allows a deactivated contact only" do
      expect(subject).not_to permit(world.admin, active)

      active.update!(deactivated_at: Time.current)

      managers.each { expect(subject).to permit(it, active) }
      refused.each { expect(subject).not_to permit(it, active) }
    end
  end

  permissions :destroy? do
    it "refuses everyone: contacts are deactivated, never deleted" do
      managers.each { expect(subject).not_to permit(it, active) }
    end
  end
end
