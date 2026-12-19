# The signed-in staff member's work queues (feature 23): counts that link to
# their lists, and the latest activity on leads they can open. Every query
# starts from the policy scopes, so staff who can't manage leads see only the
# leads assigned to them, and only lead managers see pending proposals.
class Admin::DashboardsController < Admin::BaseController
  RECENT_ACTIVITY = 10

  def show
    authorize [ :admin, :dashboard ], :show?
    leads = policy_scope([ :admin, Lead ])

    @tiles = [
      [ "New enquiries", leads.current.stage_new.count, admin_leads_path(stage: "new") ],
      [ "Qualified leads", leads.current.stage_qualified.count, admin_leads_path(stage: "qualified") ],
      (pending_proposals_tile if policy([ :admin, Proposal ]).index?),
      [ "Follow-ups due", follow_ups_due.count, admin_follow_ups_path ]
    ].compact
    @recent_activity = LeadActivity.where(lead: leads).includes(:actor, :lead).newest_first.limit(RECENT_ACTIVITY)
  end

  private
    def pending_proposals_tile
      [ "Pending proposals", policy_scope([ :admin, Proposal ]).where(status: %w[ sent viewed ]).count, admin_proposals_path ]
    end

    # The ones My follow-ups lists (open, on current leads), due by the end of today, overdue included.
    def follow_ups_due
      policy_scope([ :admin, FollowUp ]).pending.where(lead: Lead.current, due_at: ..Time.current.end_of_day)
    end
end
