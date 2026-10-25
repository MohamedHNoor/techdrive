require "rails_helper"

RSpec.describe ApplicationPolicy do
  subject { described_class }

  let(:admin) { create(:user, :admin) }

  permissions :index?, :show?, :create?, :new?, :update?, :edit?, :destroy? do
    it "denies every action by default, even for an administrator" do
      expect(subject).not_to permit(admin, Object.new)
    end
  end

  it "resolves an empty scope" do
    create(:user)

    expect(described_class::Scope.new(admin, User).resolve).to be_empty
  end
end
