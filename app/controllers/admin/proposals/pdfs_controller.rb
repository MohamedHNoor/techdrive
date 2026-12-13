# A proposal as a PDF download (docs/authorization.md §3.1), for everyone who can
# see its preview. A draft's PDF is rendered from a fresh snapshot on each request
# and never stored. An issued proposal's stored PDF is served by a redirect to a
# short-lived service URL (ADR-017); until GenerateDocumentPdfJob has stored it,
# the PDF is rendered from the issued snapshot instead.
class Admin::Proposals::PdfsController < Admin::BaseController
  # The Disk service builds its URLs from the current request's host.
  include ActiveStorage::SetCurrent

  # Checked before any lookup, so staff without access always get 403, never 404.
  before_action { authorize [ :admin, Proposal ], :show? }

  def show
    proposal = policy_scope([ :admin, Proposal ]).preload(:lead, :client_organization, :proposal_items, :proposal_milestones)
                                                 .find(params[:proposal_id])

    if proposal.draft?
      send_pdf ProposalSnapshot.build(proposal), "#{proposal.title.parameterize.presence || "proposal"}-draft.pdf"
    elsif proposal.pdf.attached?
      redirect_to proposal.pdf.url(expires_in: 5.minutes, disposition: :attachment, filename: "#{proposal.number}.pdf"),
                  allow_other_host: true
    else
      send_pdf proposal.snapshot, "#{proposal.number}.pdf"
    end
  end

  private
    def send_pdf(snapshot, filename)
      send_data ProposalPdf.new(snapshot).render, type: :pdf, disposition: :attachment, filename:
    end
end
