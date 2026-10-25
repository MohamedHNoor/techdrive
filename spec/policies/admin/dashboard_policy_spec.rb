require "rails_helper"

RSpec.describe Admin::DashboardPolicy do
  subject { described_class }

  permissions :show? do
    it "admits every active staff member" do
      world.staff.each { expect(subject).to permit(it, :dashboard) }
    end

    it "refuses client users" do
      world.clients.each { expect(subject).not_to permit(it, :dashboard) }
    end

    it "refuses a deactivated staff member" do
      world.staff_sam.update!(deactivated_at: Time.current)

      expect(subject).not_to permit(world.staff_sam, :dashboard)
    end
  end
end
