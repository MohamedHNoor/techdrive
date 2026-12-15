# Proposal emails to recipients (docs/integrations.md §3, feature 22a). Their
# text comes from the snapshot, the terms as issued, never the live record.
class ProposalMailer < ApplicationMailer
  include TracksDelivery
  helper MoneyHelper

  # The recipient's copy of an issued proposal. GenerateDocumentPdfJob calls
  # this once the PDF is stored, so the email can attach it.
  def self.deliver_issued(proposal)
    deliver_tracked_later(:issued, to: proposal.recipient_email, record: proposal)
  end

  # The subject keeps a crafted title to one line, shortened. The review link's
  # token is made while the email renders and is stored nowhere (OD-06).
  def issued
    @proposal = delivery.record
    @snapshot = @proposal.snapshot
    @review_url = proposal_review_url(@proposal.generate_token_for(:review))
    attachments["#{@snapshot["number"]}.pdf"] = { mime_type: "application/pdf", content: @proposal.pdf.download } if delivery.queued?
    tracked_mail subject: "Proposal #{@snapshot["number"]}: #{@snapshot["title"].squish.truncate(80)}"
  end
end
