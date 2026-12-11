# Notes on a lead's activity timeline (docs/authorization.md §3.1, Leads:
# notes). The server sets the kind, the actor and the time; only the text comes
# from the form.
class Admin::Leads::ActivitiesController < Admin::BaseController
  include Admin::LeadPage

  # Checked before any lookup, so staff without access always get 403, never 404.
  before_action { authorize [ :admin, LeadActivity ] }

  def create
    @lead = policy_scope([ :admin, Lead ]).find(params[:lead_id])
    @note = LeadActivity.new(lead: @lead, kind: "note", actor: Current.user, occurred_at: Time.current,
                             body: params.expect(lead_activity: [ :body ])[:body])

    if @note.save
      # Turbo follows the redirect with fetch, which drops #activity, so the
      # flash tells the page to bring the section into view itself.
      redirect_to admin_lead_path(@lead, anchor: "activity"), notice: "Note added.", flash: { scroll_to: "activity" }
    else
      prepare_lead_page(@lead, note: @note)
      render "admin/leads/show", status: :unprocessable_content
    end
  end
end
