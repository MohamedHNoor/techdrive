# The lead pipeline (docs/authorization.md §3.1, Leads: list/show): every
# current lead in a column for its stage, newest first. Cards move through
# Leads::StagesController, by drag and drop or the card's stage select.
class Admin::Leads::PipelinesController < Admin::BaseController
  # Checked before any lookup, so staff without access always get 403.
  before_action { authorize [ :admin, Lead ], :index? }

  def show
    leads = policy_scope([ :admin, Lead ]).current.includes(:assigned_to).newest_first.to_a.group_by(&:stage)
    @columns = Lead::STAGES.index_with { leads.fetch(it, []) }
  end
end
