require "rails_helper"

RSpec.describe GenerateDocumentPdfJob do
  include ActiveJob::TestHelper

  let(:proposal) { create(:proposal, :issued, title: "Clinic booking system", items: [ { description: "Design" } ]) }

  it "stores the PDF rendered from the snapshot, then queues the issued email" do
    expect { described_class.perform_now(proposal) }.to have_enqueued_mail(ProposalMailer, :issued)

    pdf = proposal.reload.pdf
    expect(pdf).to be_attached
    expect(pdf.filename.to_s).to eq("#{proposal.number}.pdf")
    expect(pdf.content_type).to eq("application/pdf")
    text = pdf_text(pdf.download).squish
    expect(text).to include("Proposal #{proposal.number}", "Clinic booking system", "Design")
    expect(text).not_to include("Draft")
    expect(EmailDelivery.sole).to have_attributes(mailer: "ProposalMailer", action: "issued", record: proposal,
                                                  recipient: proposal.recipient_email, status: "queued")
  end

  it "renders the snapshot, not the live record" do
    proposal.update_columns(title: "Changed behind the snapshot's back")

    described_class.perform_now(proposal)

    text = pdf_text(proposal.reload.pdf.download)
    expect(text).to include("Clinic booking system")
    expect(text).not_to include("Changed behind")
  end

  it "stores nothing twice and emails once when run again" do
    described_class.perform_now(proposal)
    blob = proposal.reload.pdf.blob

    expect { described_class.perform_now(proposal) }.not_to have_enqueued_mail(ProposalMailer, :issued)

    expect(proposal.reload.pdf.blob).to eq(blob)
    expect(ActiveStorage::Attachment.where(record: proposal).count).to eq(1)
    expect(EmailDelivery.count).to eq(1)
  end

  it "sends the email without rendering again when the PDF is stored but no email is recorded" do
    described_class.perform_now(proposal)
    EmailDelivery.delete_all
    blob = proposal.reload.pdf.blob

    expect { described_class.perform_now(proposal) }.to have_enqueued_mail(ProposalMailer, :issued)
    expect(proposal.reload.pdf.blob).to eq(blob)
  end

  it "raises, storing nothing and emailing no one, when the PDF cannot be stored (F-52)" do
    proposal.update_columns(recipient_email: "not-an-email")
    described_class.perform_later(proposal)

    expect { perform_enqueued_jobs(only: described_class) }.to raise_error(RuntimeError, /could not be stored/)

    expect(proposal.reload.pdf).not_to be_attached
    expect(ActiveStorage::Blob.count).to eq(0)
    expect(EmailDelivery.count).to eq(0)
    expect(enqueued_jobs).to be_empty
  end

  it "stores the PDF and emails it on the next run when writing the file fails (F-56)" do
    writes = 0
    allow(ActiveStorage::Blob.service).to receive(:upload).and_wrap_original do |original, *args, **options|
      writes += 1
      raise Errno::ENOSPC if writes == 1

      original.call(*args, **options)
    end

    expect { described_class.perform_now(proposal) }.to raise_error(Errno::ENOSPC)

    expect(proposal.reload.pdf).not_to be_attached
    expect(ActiveStorage::Blob.count).to eq(0)
    expect(EmailDelivery.count).to eq(0)

    expect { described_class.perform_now(proposal) }.to have_enqueued_mail(ProposalMailer, :issued).once

    expect(pdf_text(proposal.reload.pdf.download)).to include("Proposal #{proposal.number}")
    expect(EmailDelivery.count).to eq(1)
  end

  it "still stores the PDF after the lead is archived" do
    proposal.lead.archive!(by: world.admin)

    described_class.perform_now(proposal.reload)

    expect(proposal.reload.pdf).to be_attached
  end

  it "skips a draft" do
    draft = create(:proposal, items: [ {} ])

    expect { described_class.perform_now(draft) }.not_to have_enqueued_mail(ProposalMailer, :issued)
    expect(draft.reload.pdf).not_to be_attached
    expect(EmailDelivery.count).to eq(0)
  end

  it "takes only the proposal's GlobalID as its argument" do
    described_class.perform_later(proposal)

    expect(enqueued_jobs.sole["arguments"]).to eq([ { "_aj_globalid" => proposal.to_global_id.to_s } ])
  end

  it "is discarded when the proposal no longer exists" do
    described_class.perform_later(proposal)
    proposal.delete

    expect { perform_enqueued_jobs }.not_to raise_error
    expect(EmailDelivery.count).to eq(0)
  end
end
