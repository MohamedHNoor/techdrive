# Revising an issued proposal (docs/authorization.md §3.1, feature 22d), for
# everyone who can draft one. Crm::ProposalRevision copies it into a new draft
# linked to it; staff then edit and issue that draft as usual.
class Admin::Proposals::RevisionsController < Admin::BaseController
  NOT_REVISABLE = { "draft" => "Drafts are edited directly, not revised.",
                    "accepted" => "An accepted proposal can't be revised." }.freeze

  # Checked before any lookup, so staff without access always get 403, never 404.
  before_action { authorize [ :admin, Proposal ], :revise? }

  def create
    original = policy_scope([ :admin, Proposal ]).find(params[:proposal_id])
    revising = Crm::ProposalRevision.new(original, actor: Current.user)

    case revising.call
    when :revised
      redirect_to edit_admin_proposal_path(revising.revision), status: :see_other,
                                                                notice: "Started a revision of #{original.number}. Change what you need, then issue it."
    when :existing
      redirect_to admin_proposal_path(revising.revision), status: :see_other, notice: "#{original.number} already has a revision."
    when :not_revisable
      redirect_to admin_proposal_path(original), status: :see_other, alert: NOT_REVISABLE.fetch(original.status)
    else
      redirect_to admin_proposal_path(original), status: :see_other, alert: revising.revision.errors.full_messages.to_sentence
    end
  end
end
