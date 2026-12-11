# Marks a follow-up done (docs/authorization.md §3.1, Leads: follow-ups),
# from the lead's page or from My follow-ups. Anyone who can open the lead may
# do it; the follow-up records who did. The follow-up is found through its
# lead, so another lead's follow-up is a 404.
class Admin::Leads::FollowUps::CompletionsController < Admin::BaseController
  # Checked before any lookup, so staff without access always get 403, never 404.
  before_action { authorize [ :admin, FollowUp ], :complete? }

  def create
    lead = policy_scope([ :admin, Lead ]).find(params[:lead_id])
    follow_up = lead.follow_ups.find(params[:follow_up_id])

    message = if !follow_up.complete(by: Current.user)
      { alert: follow_up.errors.full_messages.to_sentence }
    elsif follow_up.saved_change_to_completed_at?
      { notice: "Follow-up marked done." }
    else
      { notice: "This follow-up was already done." }
    end

    # Only the one known value is honoured, so the parameter can't send anyone elsewhere.
    if params[:return_to] == "my_follow_ups"
      redirect_to admin_follow_ups_path, **message
    else
      # Turbo follows the redirect with fetch, which drops #follow-ups, so the
      # flash tells the page to bring the section into view itself.
      redirect_to admin_lead_path(lead, anchor: "follow-ups"), **message, flash: { scroll_to: "follow-ups" }
    end
  end
end
