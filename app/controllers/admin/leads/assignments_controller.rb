# Assigns a lead to a staff member, or unassigns it, from the lead's page
# (docs/authorization.md §3.1, Leads: assign). Only administrators and staff
# who manage leads may assign; the change goes on the lead's timeline, and the
# new assignee is notified unless they assigned themselves.
class Admin::Leads::AssignmentsController < Admin::BaseController
  # Checked before any lookup, so refused users always get 403, never 404.
  before_action { authorize [ :admin, Lead ], :assign? }

  def update
    lead = policy_scope([ :admin, Lead ]).find(params[:lead_id])
    assignee_id = params.expect(lead: [ :assigned_to_id ])[:assigned_to_id]
    # The current assignee stays a valid choice after deactivation, so the unchanged form changes nothing.
    assignee = assignee_id == lead.assigned_to_id ? lead.assigned_to : User.assignable.find_by(id: assignee_id) if assignee_id.present?

    if assignee_id.present? && assignee.nil?
      redirect_to admin_lead_path(lead), alert: "Choose someone from the list."
    elsif !lead.assign(assignee, by: Current.user)
      redirect_to admin_lead_path(lead), alert: lead.errors.full_messages.to_sentence
    elsif lead.saved_change_to_assigned_to_id?
      # After the lock's transaction has committed, so the job sees the new assignee.
      Notifications::Notifier.lead_assigned(lead, to: assignee, by: Current.user)
      redirect_to admin_lead_path(lead), notice: assignee ? "Assigned #{lead.contact_name} to #{assignee.name}." : "Unassigned #{lead.contact_name}."
    else
      redirect_to admin_lead_path(lead),
                  notice: assignee ? "#{lead.contact_name} is already assigned to #{assignee.name}." : "#{lead.contact_name} is already unassigned."
    end
  end
end
