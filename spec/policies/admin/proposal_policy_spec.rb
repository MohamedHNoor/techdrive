require "rails_helper"

RSpec.describe Admin::ProposalPolicy do
  subject { described_class }

  let(:refused) { [ world.staff_alex, world.staff_sam, world.staff_finance, world.staff_content, *world.clients ] }

  permissions :index?, :show?, :new?, :create?, :edit?, :update?, :revise? do
    it "admits administrators and staff who can manage leads" do
      expect(subject).to permit(world.admin, Proposal)
      expect(subject).to permit(world.staff_leads, Proposal)
      refused.each { expect(subject).not_to permit(it, Proposal) }
    end

    it "refuses staff who can manage leads once deactivated" do
      world.staff_leads.update!(deactivated_at: Time.current)

      expect(subject).not_to permit(world.staff_leads, Proposal)
    end
  end

  permissions :destroy? do
    it "refuses everyone" do
      [ world.admin, world.staff_leads ].each { expect(subject).not_to permit(it, Proposal) }
    end
  end

  describe "scope" do
    def resolve(user) = described_class::Scope.new(user, Proposal).resolve

    it "is every proposal for administrators and staff who can manage leads, and none for anyone else" do
      proposals = [ create(:proposal), create(:proposal, :for_organization) ]

      expect(resolve(world.admin)).to match_array(proposals)
      expect(resolve(world.staff_leads)).to match_array(proposals)
      [ world.staff_sam, world.staff_alex, world.acme_owner ].each { expect(resolve(it)).to be_empty }
    end

    it "is empty for staff assigned to the proposal's lead without the flag" do
      create(:proposal, lead: create(:lead, assigned_to: world.staff_sam))

      expect(resolve(world.staff_sam)).to be_empty
    end
  end
end
