require "rails_helper"

RSpec.describe StaffMembersHelper, type: :helper do
  it "labels every staff flag, in order" do
    expect(StaffMembersHelper::STAFF_PERMISSIONS.keys).to eq(User::STAFF_FLAGS)
  end

  it "lists a member's granted permissions by label" do
    membership = build(:staff_membership, can_view_finance: true, can_access_support: true)

    expect(helper.granted_staff_permissions(membership)).to eq([ "View finance", "Support access" ])
  end
end
