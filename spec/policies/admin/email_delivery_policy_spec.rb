require "rails_helper"

RSpec.describe Admin::EmailDeliveryPolicy do
  subject { described_class }

  let(:refused) { [ world.staff_alex, world.staff_leads, world.staff_finance, world.staff_content, *world.clients ] }

  permissions :index? do
    it "admits administrators only" do
      expect(subject).to permit(world.admin, EmailDelivery)
      refused.each { expect(subject).not_to permit(it, EmailDelivery) }
    end

    it "refuses an administrator once deactivated" do
      world.admin.update!(deactivated_at: Time.current)

      expect(subject).not_to permit(world.admin, EmailDelivery)
    end
  end

  permissions :show?, :create?, :update?, :destroy? do
    it "refuses everyone: the log is read-only" do
      expect(subject).not_to permit(world.admin, EmailDelivery)
    end
  end

  describe "scope" do
    def resolve(user) = described_class::Scope.new(user, EmailDelivery).resolve

    it "gives administrators every row and everyone else none" do
      delivery = create(:email_delivery)

      expect(resolve(world.admin)).to eq([ delivery ])
      refused.each { expect(resolve(it)).to be_empty }
    end
  end
end
