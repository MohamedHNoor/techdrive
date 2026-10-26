# Four more staff capability flags (docs/authorization.md §2.1). Each is stored
# now and enforced by the feature that builds the screens it opens.
class AddCapabilityFlagsToStaffMemberships < ActiveRecord::Migration[8.1]
  def change
    change_table :staff_memberships, bulk: true do |t|
      t.boolean :can_access_support, null: false, default: false
      t.boolean :can_manage_projects, null: false, default: false
      t.boolean :can_approve_time, null: false, default: false
      t.boolean :can_view_reports, null: false, default: false
    end
  end
end
