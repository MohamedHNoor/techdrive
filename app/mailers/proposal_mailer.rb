# Proposal emails (docs/integrations.md §3). The recipient gets the issued
# proposal (feature 22a), and the agency inbox hears of their decision (22c).
# Proposal text comes from the snapshot, the terms as issued, never the live record.
class ProposalMailer < ApplicationMailer
  include TracksDelivery
  helper MoneyHelper, ProposalsHelper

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

  # The agency inbox's notice of the recipient's decision, after it is committed.
  def self.deliver_decision(acceptance)
    deliver_tracked_later(acceptance.decision, to: admin_notification_email, record: acceptance)
  end

  # Staff-only: the signer's name, email and reason are what the recipient
  # typed, shown as escaped text and never in the subject. No review link.
  def accepted = decision_mail

  def rejected = decision_mail

  private
    def decision_mail
      @acceptance = delivery.record
      @proposal = @acceptance.proposal
      @snapshot = @proposal.snapshot
      tracked_mail subject: "Proposal #{@snapshot["number"]} #{@acceptance.decision}: #{@snapshot["title"].squish.truncate(80)}"
    end
end
