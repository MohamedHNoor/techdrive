# Preview at http://localhost:3000/rails/mailers/proposal_mailer
#
# The email attaches the stored PDF, so this previews the newest issued
# proposal in the development database that has one.
class ProposalMailerPreview < ActionMailer::Preview
  def issued
    proposal = Proposal.where.not(status: "draft").joins(:pdf_attachment).order(issued_at: :desc).first or
      raise "Issue a proposal in development first: this email attaches its stored PDF."
    delivery = EmailDelivery.new(mailer: "ProposalMailer", action: "issued", recipient: proposal.recipient_email, record: proposal)
    ProposalMailer.with(delivery:).issued
  end
end
