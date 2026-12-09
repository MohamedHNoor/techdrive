require "rails_helper"

RSpec.describe Admin::LeadActivityPolicy do
  subject { described_class }

  let(:refused) { [ world.staff_alex, world.staff_sam, world.staff_finance, world.staff_content, *world.clients ] }

  permissions :create? do
    it "admits administrators and staff who can manage leads" do
      expect(subject).to permit(world.admin, LeadActivity)
      expect(subject).to permit(world.staff_leads, LeadActivity)
      refused.each { expect(subject).not_to permit(it, LeadActivity) }
    end

    it "refuses staff who can manage leads once deactivated" do
      world.staff_leads.update!(deactivated_at: Time.current)

      expect(subject).not_to permit(world.staff_leads, LeadActivity)
    end
  end

  permissions :index?, :show?, :update?, :destroy? do
    it "refuses everyone: notes are added, never listed apart from their lead, changed or deleted" do
      [ world.admin, world.staff_leads ].each { expect(subject).not_to permit(it, LeadActivity) }
    end
  end
end
