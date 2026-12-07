require "rails_helper"

RSpec.describe Admin::ClientOrganizationPolicy do
  subject { described_class }

  let(:refused) { [ world.staff_alex, world.staff_sam, world.staff_finance, world.staff_content, *world.clients ] }

  permissions :index?, :show?, :new?, :create?, :edit?, :update? do
    it "admits administrators and staff who can manage leads" do
      expect(subject).to permit(world.admin, ClientOrganization)
      expect(subject).to permit(world.staff_leads, ClientOrganization)
      refused.each { expect(subject).not_to permit(it, ClientOrganization) }
    end

    it "refuses staff who can manage leads once deactivated" do
      world.staff_leads.update!(deactivated_at: Time.current)

      expect(subject).not_to permit(world.staff_leads, ClientOrganization)
    end
  end

  permissions :destroy? do
    it "refuses everyone: organisations are archived, never deleted" do
      [ world.admin, world.staff_leads ].each { expect(subject).not_to permit(it, ClientOrganization) }
    end
  end

  describe "scope" do
    def resolve(user) = described_class::Scope.new(user, ClientOrganization).resolve

    it "is every organisation for administrators and staff who can manage leads, and none for anyone else" do
      organizations = [ create(:client_organization), create(:client_organization, :archived) ]

      expect(resolve(world.admin)).to match_array(organizations)
      expect(resolve(world.staff_leads)).to match_array(organizations)
      [ world.staff_sam, world.staff_alex ].each { expect(resolve(it)).to be_empty }
    end
  end
end
