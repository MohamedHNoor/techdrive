require "rails_helper"

RSpec.describe Admin::LeadPolicy do
  subject { described_class }

  let(:refused) { [ world.staff_alex, world.staff_sam, world.staff_finance, world.staff_content, *world.clients ] }

  permissions :index?, :show? do
    it "admits administrators and staff who can manage leads" do
      expect(subject).to permit(world.admin, Lead)
      expect(subject).to permit(world.staff_leads, Lead)
      refused.each { expect(subject).not_to permit(it, Lead) }
    end

    it "refuses staff who can manage leads once deactivated" do
      world.staff_leads.update!(deactivated_at: Time.current)

      expect(subject).not_to permit(world.staff_leads, Lead)
    end
  end

  permissions :update? do
    it "admits administrators and staff who can manage leads, to change stages and archive" do
      expect(subject).to permit(world.admin, Lead)
      expect(subject).to permit(world.staff_leads, Lead)
      refused.each { expect(subject).not_to permit(it, Lead) }
    end

    it "refuses staff who can manage leads once deactivated" do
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

    it "is every lead for administrators and staff who can manage leads, and none for anyone else" do
      leads = [ create(:lead), create(:lead, source: "referral") ]

      expect(resolve(world.admin)).to match_array(leads)
      expect(resolve(world.staff_leads)).to match_array(leads)
      [ world.staff_sam, world.acme_owner ].each { expect(resolve(it)).to be_empty }
    end
  end
end
