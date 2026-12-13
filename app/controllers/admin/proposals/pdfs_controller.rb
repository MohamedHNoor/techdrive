# A proposal as a PDF download (docs/authorization.md §3.1, feature 21d), for
# everyone who can see its preview. A draft's PDF is rendered from a fresh
# snapshot on each request and never stored; feature 22 stores the issued one.
class Admin::Proposals::PdfsController < Admin::BaseController
  # Checked before any lookup, so staff without access always get 403, never 404.
  before_action { authorize [ :admin, Proposal ], :show? }

  def show
    proposal = policy_scope([ :admin, Proposal ]).preload(:lead, :client_organization, :proposal_items, :proposal_milestones)
                                                 .find(params[:proposal_id])

    send_data ProposalPdf.new(ProposalSnapshot.build(proposal)).render,
              type: :pdf, disposition: :attachment, filename: "#{proposal.title.parameterize.presence || "proposal"}-draft.pdf"
  end
end
