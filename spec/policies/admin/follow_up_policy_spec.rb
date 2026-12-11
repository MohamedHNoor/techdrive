require "rails_helper"

RSpec.describe Admin::FollowUpPolicy do
  subject { described_class }

  permissions :index?, :create?, :complete? do
    it "admits every active staff member; the lead scope decides which leads" do
      [ world.admin, world.staff_leads, world.staff_alex, world.staff_sam, world.staff_finance, world.staff_content ]
        .each { expect(subject).to permit(it, FollowUp) }
      world.clients.each { expect(subject).not_to permit(it, FollowUp) }
    end

    it "refuses staff once deactivated" do
      world.staff_sam.update!(deactivated_at: Time.current)

      expect(subject).not_to permit(world.staff_sam, FollowUp)
    end
  end

  permissions :choose_assignee? do
    it "admits only administrators and staff who manage leads" do
      [ world.admin, world.staff_leads ].each { expect(subject).to permit(it, FollowUp) }
      [ world.staff_alex, world.staff_sam, world.staff_finance, world.staff_content, *world.clients ]
        .each { expect(subject).not_to permit(it, FollowUp) }
    end
  end

  permissions :show?, :update?, :destroy? do
    it "refuses everyone: follow-ups are shown with their lead, marked done, and never edited or deleted" do
      [ world.admin, world.staff_leads ].each { expect(subject).not_to permit(it, FollowUp) }
    end
  end

  describe "scope" do
    def resolve(user) = described_class::Scope.new(user, FollowUp).resolve

    let(:lead) { create(:lead) }

    it "is the user's own follow-ups on leads they can open" do
      lead.assign(world.staff_sam, by: world.admin)
      sams = create(:follow_up, lead: lead, assigned_to: world.staff_sam)
      admins = create(:follow_up, lead: lead, assigned_to: world.admin)
      on_another_lead = create(:follow_up, assigned_to: world.admin)

      expect(resolve(world.staff_sam)).to contain_exactly(sams)
      expect(resolve(world.admin)).to contain_exactly(admins, on_another_lead)
      expect(resolve(world.staff_leads)).to be_empty
    end

    it "drops a follow-up once its assignee can no longer open the lead" do
      lead.assign(world.staff_sam, by: world.admin)
      create(:follow_up, lead: lead, assigned_to: world.staff_sam)
      lead.assign(world.staff_alex, by: world.admin)

      expect(resolve(world.staff_sam)).to be_empty
    end

    it "is empty for client users and deactivated staff" do
      create(:follow_up, assigned_to: world.admin)
      world.admin.update!(deactivated_at: Time.current)

      [ world.admin, *world.clients ].each { expect(resolve(it)).to be_empty }
    end
  end
end
