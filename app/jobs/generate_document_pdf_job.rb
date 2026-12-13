# Stores an issued document's PDF, rendered only from its snapshot (ADR-013,
# docs/integrations.md §5), then has the email that attaches it sent. Feature
# 22a does this for proposals; Crm::ProposalIssuance enqueues it after the
# issue commits. A re-run finds the file stored and the email recorded, so it
# adds neither a second time; after a failed write it finds nothing stored and
# tries again. The job's only argument is the record's GlobalID.
class GenerateDocumentPdfJob < ApplicationJob
  discard_on ActiveJob::DeserializationError

  def perform(proposal)
    return if proposal.draft?

    store_pdf(proposal) unless proposal.pdf.attached?
    ProposalMailer.deliver_issued(proposal) unless EmailDelivery.exists?(record: proposal, mailer: "ProposalMailer", action: "issued")
  end

  private
    # The file is written before it is attached, so a failed write or a refused
    # attach leaves no attachment without its file, and the next run stores it
    # again. Attaching the file directly would commit the attachment first and
    # write the file only after the commit.
    def store_pdf(proposal)
      io = StringIO.new(ProposalPdf.new(proposal.snapshot).render)
      blob = ActiveStorage::Blob.create_after_unfurling!(io:, filename: "#{proposal.number}.pdf", content_type: "application/pdf",
                                                         identify: false)
      blob.upload_without_unfurling(io)
      # Attaching saves the proposal, which an issued proposal allows only with no column changes.
      proposal.pdf.attach(blob) or
        raise "The PDF of proposal #{proposal.id} could not be stored: #{proposal.errors.full_messages.to_sentence}"
    rescue StandardError
      blob&.purge
      raise
    end
end
