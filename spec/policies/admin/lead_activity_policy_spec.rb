require "rails_helper"

RSpec.describe Admin::LeadActivityPolicy do
  subject { described_class }

  permissions :create? do
    it "admits every active staff member; the lead scope decides which leads" do
      [ world.admin, world.staff_leads, world.staff_alex, world.staff_sam, world.staff_finance, world.staff_content ]
        .each { expect(subject).to permit(it, LeadActivity) }
      world.clients.each { expect(subject).not_to permit(it, LeadActivity) }
    end

    it "refuses staff once deactivated" do
      world.staff_sam.update!(deactivated_at: Time.current)

      expect(subject).not_to permit(world.staff_sam, LeadActivity)
    end
  end

  permissions :index?, :show?, :update?, :destroy? do
    it "refuses everyone: notes are added, never listed apart from their lead, changed or deleted" do
      [ world.admin, world.staff_leads ].each { expect(subject).not_to permit(it, LeadActivity) }
    end
  end
end
