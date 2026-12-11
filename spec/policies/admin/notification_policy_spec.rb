require "rails_helper"

RSpec.describe Admin::NotificationPolicy do
  subject { described_class }

  let(:staff) { [ world.admin, world.staff_leads, world.staff_alex, world.staff_sam, world.staff_finance, world.staff_content ] }

  permissions :index?, :update? do
    it "admits every active staff member; the scope keeps each to their own" do
      staff.each { expect(subject).to permit(it, Notification) }
      world.clients.each { expect(subject).not_to permit(it, Notification) }
    end

    it "refuses staff once deactivated" do
      world.staff_sam.update!(deactivated_at: Time.current)

      expect(subject).not_to permit(world.staff_sam, Notification)
    end
  end

  permissions :show?, :create?, :destroy? do
    it "refuses everyone: notifications are listed and marked read, never opened, made or deleted here" do
      [ world.admin, world.staff_sam ].each { expect(subject).not_to permit(it, Notification) }
    end
  end

  describe "scope" do
    def resolve(user) = described_class::Scope.new(user, Notification).resolve

    it "is only the user's own notifications, and none for anyone but staff" do
      admins = create(:notification, recipient: world.admin)
      sams = create(:notification, recipient: world.staff_sam)

      expect(resolve(world.admin)).to contain_exactly(admins)
      expect(resolve(world.staff_sam)).to contain_exactly(sams)
      expect(resolve(world.staff_leads)).to be_empty
      world.clients.each { expect(resolve(it)).to be_empty }

      world.staff_sam.update!(deactivated_at: Time.current)
      expect(resolve(world.staff_sam)).to be_empty
    end
  end
end
