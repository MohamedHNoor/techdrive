require "rails_helper"

RSpec.describe Admin::StyleguidePolicy do
  subject { described_class }

  permissions :show?, :update? do
    it "admits administrators" do
      expect(subject).to permit(world.admin, :styleguide)
    end

    it "refuses other staff and every client" do
      [ world.staff_alex, world.staff_sam, world.staff_finance, *world.clients ].each do |user|
        expect(subject).not_to permit(user, :styleguide)
      end
    end

    it "refuses a deactivated administrator" do
      world.admin.update!(deactivated_at: Time.current)

      expect(subject).not_to permit(world.admin, :styleguide)
    end
  end
end
