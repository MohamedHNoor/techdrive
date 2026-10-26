require "rails_helper"

RSpec.describe Admin::StaffMembershipPolicy do
  subject { described_class }

  let(:other) { world.staff_sam.staff_membership }
  let(:own) { world.admin.staff_membership }
  let(:refused) { [ world.staff_alex, world.staff_sam, world.staff_finance, *world.clients ] }

  permissions :index?, :new?, :create?, :edit?, :update? do
    it "admits administrators only" do
      expect(subject).to permit(world.admin, StaffMembership)
      refused.each { expect(subject).not_to permit(it, StaffMembership) }
    end

    it "refuses a deactivated administrator" do
      world.admin.update!(deactivated_at: Time.current)

      expect(subject).not_to permit(world.admin, StaffMembership)
    end
  end

  permissions :deactivate? do
    it "lets an administrator deactivate someone else who is active" do
      expect(subject).to permit(world.admin, other)
      expect(subject).not_to permit(world.admin, own)
      expect(subject).not_to permit(world.staff_alex, other)
    end

    it "refuses an account that is already deactivated" do
      world.staff_sam.update!(deactivated_at: Time.current)

      expect(subject).not_to permit(world.admin, other)
    end
  end

  permissions :reactivate? do
    it "lets an administrator reactivate a deactivated account only" do
      expect(subject).not_to permit(world.admin, other)

      world.staff_sam.update!(deactivated_at: Time.current)

      expect(subject).to permit(world.admin, other)
      expect(subject).not_to permit(world.staff_alex, other)
    end
  end

  permissions :resend_invitation? do
    it "lets an administrator resend a pending invitation for an active account" do
      pending = create(:user, :invited, :staff).staff_membership

      expect(subject).to permit(world.admin, pending)
      expect(subject).not_to permit(world.admin, other)
      expect(subject).not_to permit(world.staff_alex, pending)

      pending.user.update!(deactivated_at: Time.current)

      expect(subject).not_to permit(world.admin, pending)
    end
  end

  describe "scope" do
    it "returns every membership to administrators and none to anyone else" do
      world.staff

      expect(described_class::Scope.new(world.admin, StaffMembership).resolve).to match_array(StaffMembership.all)
      expect(described_class::Scope.new(world.staff_alex, StaffMembership).resolve).to be_empty
    end
  end
end
