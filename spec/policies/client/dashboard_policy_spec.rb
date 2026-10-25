require "rails_helper"

RSpec.describe Client::DashboardPolicy do
  subject { described_class }

  permissions :show? do
    it "admits every client user, whatever their role or flags" do
      world.clients.each { expect(subject).to permit(it, :dashboard) }
    end

    it "refuses staff" do
      world.staff.each { expect(subject).not_to permit(it, :dashboard) }
    end

    it "refuses a client whose membership is deactivated" do
      world.acme_collaborator.organization_memberships.first.update!(deactivated_at: Time.current)

      expect(subject).not_to permit(world.acme_collaborator, :dashboard)
    end
  end
end
