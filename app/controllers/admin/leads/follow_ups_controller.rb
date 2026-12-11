# Adds a follow-up to a lead from the lead's page (docs/authorization.md §3.1,
# Leads: follow-ups). The server sets the lead and, unless the user manages
# leads, the assignee: everyone else's follow-ups go to themselves.
class Admin::Leads::FollowUpsController < Admin::BaseController
  include Admin::LeadPage

  # Checked before any lookup, so staff without access always get 403, never 404.
  before_action { authorize [ :admin, FollowUp ] }

  def create
    lead = policy_scope([ :admin, Lead ]).find(params[:lead_id])
    given = params.expect(follow_up: [ :due_at, :note, :assigned_to_id ])
    assignee_id = policy([ :admin, FollowUp ]).choose_assignee? ? given[:assigned_to_id] : Current.user.id
    follow_up = lead.follow_ups.new(due_at: given[:due_at], note: given[:note], assigned_to_id: assignee_id)

    if follow_up.save
      # Turbo follows the redirect with fetch, which drops #follow-ups, so the
      # flash tells the page to bring the section into view itself.
      redirect_to admin_lead_path(lead, anchor: "follow-ups"), notice: "Follow-up added for #{l(follow_up.due_at, format: :long)}.",
                                                              flash: { scroll_to: "follow-ups" }
    else
      # An archived lead's page has no form, so its refusal is shown as an alert instead.
      flash.now[:alert] = follow_up.errors.full_messages.to_sentence if lead.archived?
      prepare_lead_page(lead, follow_up: follow_up)
      render "admin/leads/show", status: :unprocessable_content
    end
  end
end
