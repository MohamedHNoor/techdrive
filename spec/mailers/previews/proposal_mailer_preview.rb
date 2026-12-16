# Preview at http://localhost:3000/rails/mailers/proposal_mailer
#
# The issued email attaches the stored PDF, so it previews the newest issued
# proposal in the development database that has one.
class ProposalMailerPreview < ActionMailer::Preview
  def issued
    proposal = Proposal.where.not(status: "draft").joins(:pdf_attachment).order(issued_at: :desc).first or
      raise "Issue a proposal in development first: this email attaches its stored PDF."
    delivery = EmailDelivery.new(mailer: "ProposalMailer", action: "issued", recipient: proposal.recipient_email, record: proposal)
    ProposalMailer.with(delivery:).issued
  end

  # The agency inbox's notices of a decision, from the newest of each in the development database.
  def accepted = decision_preview("accepted")
  def rejected = decision_preview("rejected")

  private
    def decision_preview(decision)
      acceptance = ProposalAcceptance.where(decision:).order(decided_at: :desc).first or
        raise "Have a recipient #{decision.delete_suffix("ed")} a proposal in development first."
      delivery = EmailDelivery.new(mailer: "ProposalMailer", action: decision, recipient: ProposalMailer.admin_notification_email,
                                   record: acceptance)
      ProposalMailer.with(delivery:).public_send(decision)
    end
end
