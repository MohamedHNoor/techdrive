require "rails_helper"

RSpec.describe Admin::LeadPolicy do
  subject { described_class }

  let(:staff) { [ world.admin, world.staff_leads, world.staff_alex, world.staff_sam, world.staff_finance, world.staff_content ] }

  permissions :index?, :show?, :update? do
    it "admits every active staff member; the scope decides which leads" do
      staff.each { expect(subject).to permit(it, Lead) }
      world.clients.each { expect(subject).not_to permit(it, Lead) }
    end

    it "refuses staff once deactivated" do
      world.staff_sam.update!(deactivated_at: Time.current)

      expect(subject).not_to permit(world.staff_sam, Lead)
    end
  end

  permissions :assign? do
    it "admits administrators and staff who can manage leads" do
      expect(subject).to permit(world.admin, Lead)
      expect(subject).to permit(world.staff_leads, Lead)
      [ world.staff_alex, world.staff_sam, world.staff_finance, world.staff_content, *world.clients ]
        .each { expect(subject).not_to permit(it, Lead) }
    end

    it "refuses staff who can manage leads once deactivated" do
      world.staff_leads.update!(deactivated_at: Time.current)

      expect(subject).not_to permit(world.staff_leads, Lead)
    end
  end

  permissions :convert? do
    it "admits administrators and staff who can manage leads, and no one once deactivated" do
      expect(subject).to permit(world.admin, Lead)
      expect(subject).to permit(world.staff_leads, Lead)
      [ world.staff_alex, world.staff_sam, world.staff_finance, world.staff_content, *world.clients ]
        .each { expect(subject).not_to permit(it, Lead) }

      world.staff_leads.update!(deactivated_at: Time.current)
      expect(subject).not_to permit(world.staff_leads, Lead)
    end
  end

  permissions :create?, :destroy? do
    it "refuses everyone: leads come from enquiries and are archived, never deleted" do
      [ world.admin, world.staff_leads ].each { expect(subject).not_to permit(it, Lead) }
    end
  end

  describe "scope" do
    def resolve(user) = described_class::Scope.new(user, Lead).resolve

    let!(:sams) { create(:lead, assigned_to: world.staff_sam) }
    let!(:alexs) { create(:lead, source: "referral", assigned_to: world.staff_alex) }
    let!(:unassigned) { create(:lead) }

    it "is every lead for administrators and staff who can manage leads" do
      expect(resolve(world.admin)).to contain_exactly(sams, alexs, unassigned)
      expect(resolve(world.staff_leads)).to contain_exactly(sams, alexs, unassigned)
    end

    it "is only their assigned leads for other staff, and none for anyone else" do
      expect(resolve(world.staff_sam)).to contain_exactly(sams)
      expect(resolve(world.staff_alex)).to contain_exactly(alexs)
      expect(resolve(world.staff_finance)).to be_empty
      expect(resolve(world.acme_owner)).to be_empty
    end

    it "is none for staff once deactivated, even with assigned leads" do
      world.staff_sam.staff_membership.update!(deactivated_at: Time.current)

      expect(resolve(world.staff_sam.reload)).to be_empty
    end
  end
end
