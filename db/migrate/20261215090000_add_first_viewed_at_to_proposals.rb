class AddFirstViewedAtToProposals < ActiveRecord::Migration[8.1]
  def change
    # Feature 22b: the first time the recipient opens the signed review link
    # (OD-06 step 3). A viewed proposal always has that time; a later status keeps it.
    add_column :proposals, :first_viewed_at, :datetime
    add_check_constraint :proposals, "status <> 'viewed' OR first_viewed_at IS NOT NULL", name: "proposals_viewed_check"

    # The recipient acts through a signed link, as neither a user nor the
    # system (owner decision 2026-12-15); 22c's accept and reject reuse it.
    remove_check_constraint :audit_logs, "actor_label IN ('user', 'system', 'stripe', 'resend')", name: "audit_logs_actor_label_check"
    add_check_constraint :audit_logs, "actor_label IN ('user', 'system', 'stripe', 'resend', 'recipient')",
                         name: "audit_logs_actor_label_check"
  end
end
