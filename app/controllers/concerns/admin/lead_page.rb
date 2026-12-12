# What the lead's page (admin/leads/show) needs. The page is rendered by the
# lead's own action and, with errors, by the note and follow-up forms, so they
# all load it here and the view runs no queries.
module Admin::LeadPage
  extend ActiveSupport::Concern

  private
    # Callers that are re-rendering a form pass its record with the errors.
    def prepare_lead_page(lead, note: nil, follow_up: nil)
      @lead = lead
      @activities = lead.activity_timeline.load
      @note = note || LeadActivity.new(kind: "note")
      follow_ups = lead.follow_ups.includes(:assigned_to, :completed_by)
      @pending_follow_ups = follow_ups.pending.soonest_first.load
      @done_follow_ups = follow_ups.done.recently_done_first.load
      @follow_up_assignees = lead.follow_up_assignees.pluck(:name, :id) if policy([ :admin, FollowUp ]).choose_assignee?
      @follow_up = follow_up || FollowUp.new(assigned_to_id: default_follow_up_assignee_id(lead))
      # Only for people who can work on proposals; the page hides the section from everyone else.
      @proposals = policy_scope([ :admin, Proposal ]).where(lead: lead).newest_first.load if policy([ :admin, Proposal ]).index?
    end

    # The lead's assignee when they can be chosen, otherwise the signed-in user.
    def default_follow_up_assignee_id(lead)
      choices = @follow_up_assignees&.map(&:last) || []
      choices.include?(lead.assigned_to_id) ? lead.assigned_to_id : Current.user.id
    end
end
