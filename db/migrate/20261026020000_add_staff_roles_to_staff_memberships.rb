# Job roles for invited staff (labels only; access comes from the staff flags).
# The single administrator keeps role "admin".
class AddStaffRolesToStaffMemberships < ActiveRecord::Migration[8.1]
  def change
    remove_check_constraint :staff_memberships, "role IN ('admin', 'staff')", name: "staff_memberships_role_check"
    add_check_constraint :staff_memberships, "role IN ('admin', 'staff', 'developer', 'customer_support', 'bookkeeper')",
      name: "staff_memberships_role_check"
  end
end
