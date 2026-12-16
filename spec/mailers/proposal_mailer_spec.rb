require "rails_helper"

RSpec.describe ProposalMailer do
  include ActiveJob::TestHelper

  let(:proposal) do
    create(:proposal, :issued, title: "Clinic booking system", recipient_name: "Aroha Ngata", recipient_email: "aroha@example.test",
                               expires_on: Date.new(2027, 1, 14), tax_rate_percent: "15", tax_label: "GST",
                               items: [ { description: "Design", quantity: "1", unit_amount: "1000.00" } ])
  end

  before do
    travel_to Time.zone.local(2026, 12, 14, 10)
    GenerateDocumentPdfJob.perform_now(proposal)
    EmailDelivery.delete_all
  end

  describe ".deliver_issued" do
    it "queues the email to the recipient with a delivery row, and hands the job only the row" do
      expect { described_class.deliver_issued(proposal) }.to have_enqueued_mail(described_class, :issued)

      expect(EmailDelivery.sole).to have_attributes(mailer: "ProposalMailer", action: "issued", record: proposal,
                                                    recipient: "aroha@example.test", status: "queued")
      expect(enqueued_jobs.map { it["arguments"] }.inspect).not_to include("Aroha", "aroha@example.test", "Clinic booking")
    end

    it "sends it with the PDF and marks the row sent" do
      perform_enqueued_jobs { described_class.deliver_issued(proposal) }

      mail = ActionMailer::Base.deliveries.sole
      expect(mail.to).to eq([ "aroha@example.test" ])
      expect(mail.attachments.sole.filename).to eq("#{proposal.number}.pdf")
      expect(EmailDelivery.sole).to have_attributes(status: "sent", subject: "Proposal #{proposal.number}: Clinic booking system")
    end
  end

  describe "#issued" do
    let(:delivery) { create(:email_delivery, mailer: "ProposalMailer", action: "issued", record: proposal, recipient: "aroha@example.test") }
    let(:mail) { described_class.with(delivery:).issued }

    it "attaches the stored PDF" do
      attachment = mail.attachments.sole

      expect(attachment.filename).to eq("#{proposal.number}.pdf")
      expect(attachment.mime_type).to eq("application/pdf")
      expect(attachment.body.decoded).to eq(proposal.pdf.download)
    end

    it "gives the number, title, total, expiry and the attached PDF" do
      expect(mail.to).to eq([ "aroha@example.test" ])
      expect(mail.subject).to eq("Proposal #{proposal.number}: Clinic booking system")
      [ mail.text_part, mail.html_part ].each do |part|
        expect(part.body.to_s).to include("Hello Aroha Ngata,", "TechDrive has sent you proposal", proposal.number, "Clinic booking system",
                                          "NZD 1,150.00", "14 January 2027", "The proposal is attached as a PDF.")
        expect(part.body.to_s).not_to include("Questions?")
      end
    end

    it "links to the review page with a token that opens this proposal, and says how long the link works" do
      [ mail.text_part, mail.html_part ].each do |part|
        token = part.body.to_s[%r{/proposal_reviews/([^"\s<]+)}, 1]

        expect(token).to be_present
        expect(Proposal.find_for_review(CGI.unescape(token))).to eq(proposal)
        expect(part.body.to_s).to include("The link works for 30 days, or until the expiry date if that is sooner.")
      end
      expect(mail.html_part.body.to_s).to include(">Review the proposal online</a>")
      expect(mail.text_part.body.to_s).to include("Review the proposal online: http")
    end

    it "offers the agency's email and phone for questions when the snapshot has them" do
      SiteSetting.current.update!(contact_email: "hello@techdrive.test", phone: "+64 9 555 0100")
      issued = create(:proposal, :issued, expires_on: Date.new(2027, 1, 14))
      issued.pdf.attach(io: StringIO.new("%PDF-1.4"), filename: "#{issued.number}.pdf", content_type: "application/pdf")
      delivery = create(:email_delivery, mailer: "ProposalMailer", action: "issued", record: issued, recipient: issued.recipient_email)

      [ described_class.with(delivery:).issued.text_part, described_class.with(delivery:).issued.html_part ].each do |part|
        expect(part.body.to_s).to include("Questions? Contact TechDrive at hello@techdrive.test or +64 9 555 0100.")
      end
    end

    it "uses the snapshot, not the live record" do
      proposal.update_columns(title: "Changed later", recipient_name: "Someone Else", total_cents: 1)

      [ mail.text_part, mail.html_part ].each do |part|
        expect(part.body.to_s).to include("Aroha Ngata", "Clinic booking system", "NZD 1,150.00")
        expect(part.body.to_s).not_to include("Changed later", "Someone Else")
      end
    end

    it "keeps a crafted title to one subject line, shortened, and escapes it in the HTML part" do
      snapshot = proposal.snapshot.merge("title" => "<b>Clinic</b>\r\nBcc: someone@example.test #{"x" * 100}")
      proposal.update_columns(snapshot: snapshot)

      expect(mail.subject).to start_with("Proposal #{proposal.number}: <b>Clinic</b> Bcc: someone@example.test x").and end_with("...")
      expect(mail.subject.length).to eq("Proposal #{proposal.number}: ".length + 80)
      expect(mail.bcc).to be_nil
      expect(mail.html_part.body.to_s).to include("&lt;b&gt;Clinic&lt;/b&gt;")
      expect(mail.html_part.body.to_s).not_to include("<b>Clinic")
    end

    it "builds nothing for a delivery that is no longer queued" do
      delivery.update!(status: "sent", sent_at: Time.current)

      expect(mail.message).to be_a(ActionMailer::Base::NullMail)
    end
  end

  describe ".deliver_decision" do
    before do
      allow(ENV).to receive(:[]).and_call_original
      allow(ENV).to receive(:[]).with("ADMIN_NOTIFICATION_EMAIL").and_return("studio@techdrive.test")
    end

    it "queues the acceptance notice to the agency inbox, with a delivery row for the decision" do
      acceptance = create(:proposal_acceptance, proposal:)

      expect { described_class.deliver_decision(acceptance) }.to have_enqueued_mail(described_class, :accepted)
      expect(EmailDelivery.sole).to have_attributes(mailer: "ProposalMailer", action: "accepted", record: acceptance,
                                                    recipient: "studio@techdrive.test", status: "queued")
      expect(enqueued_jobs.map { it["arguments"] }.inspect).not_to include("Jordan", "Clinic booking")
    end

    it "queues the rejection notice the same way" do
      acceptance = create(:proposal_acceptance, :rejected, proposal:)

      expect { described_class.deliver_decision(acceptance) }.to have_enqueued_mail(described_class, :rejected)
      expect(EmailDelivery.sole).to have_attributes(action: "rejected", record: acceptance, recipient: "studio@techdrive.test")
    end
  end

  describe "#accepted and #rejected" do
    def notice(acceptance)
      delivery = create(:email_delivery, mailer: "ProposalMailer", action: acceptance.decision, record: acceptance,
                                         recipient: "studio@techdrive.test")
      described_class.with(delivery:).public_send(acceptance.decision)
    end

    def bodies(mail) = [ mail.text_part.body.to_s, mail.html_part.body.to_s ]

    let(:accepted) do
      create(:proposal_acceptance, proposal:, signer_name: "Aroha Ngata", signer_email: "aroha@example.test",
                                   decided_at: Time.zone.local(2026, 12, 14, 10, 30))
    end

    it "tells the agency inbox who accepted which proposal and when, with a link to it and no review link" do
      mail = notice(accepted)

      expect(mail.to).to eq([ "studio@techdrive.test" ])
      expect(mail.subject).to eq("Proposal #{proposal.number} accepted: Clinic booking system")
      bodies(mail).each do |body|
        expect(body).to include("Aroha Ngata", "(aroha@example.test) accepted proposal", proposal.number, "Clinic booking system",
                                "Jordan Lee (Harbour &", "NZD 1,150.00", "14 December 2026, 10:30 AM",
                                "http://example.com/admin/proposals/#{proposal.id}")
        expect(body).not_to include("proposal_reviews", "Reason")
      end
      expect(mail.html_part.body.to_s).to include("Jordan Lee (Harbour &amp; Co.)", ">Open the proposal</a>")
      expect(mail.text_part.body.to_s).to include("For: Jordan Lee (Harbour & Co.)", "Open the proposal: http://example.com/admin/proposals/")
    end

    it "gives a rejection's reason, keeping its line breaks" do
      rejected = create(:proposal_acceptance, :rejected, proposal:, reason: "Budget moved.\nMaybe next year.")
      mail = notice(rejected)

      expect(mail.subject).to eq("Proposal #{proposal.number} rejected: Clinic booking system")
      bodies(mail).each { expect(it).to include("rejected proposal", "Reason:", "Budget moved.\nMaybe next year.") }
    end

    it "says when a rejection gave no reason" do
      mail = notice(create(:proposal_acceptance, :rejected, proposal:, reason: nil))

      bodies(mail).each { expect(it).to include("Reason:", "No reason given") }
    end

    it "names an organisation's proposal by the organisation" do
      organization = create(:client_organization, name: "Harbour Clinic Ltd")
      issued = create(:proposal, :for_organization, :issued, client_organization: organization)

      bodies(notice(create(:proposal_acceptance, proposal: issued))).each { expect(it).to include("For: Harbour Clinic Ltd") }
    end

    it "escapes what the recipient typed in the HTML part and keeps it out of the subject" do
      crafted = create(:proposal_acceptance, :rejected, proposal:, signer_name: "<b>Eve</b>\r\nBcc: x@example.test",
                                                         reason: "<script>alert(1)</script>")
      mail = notice(crafted)

      expect(mail.subject).to eq("Proposal #{proposal.number} rejected: Clinic booking system")
      expect(mail.bcc).to be_nil
      expect(mail.html_part.body.to_s).to include("&lt;b&gt;Eve&lt;/b&gt;", "&lt;script&gt;alert(1)&lt;/script&gt;")
      expect(mail.html_part.body.to_s).not_to include("<b>Eve", "<script>")
    end

    it "sends through the delivery log, and builds nothing for a delivery that is no longer queued" do
      perform_enqueued_jobs { described_class.deliver_decision(accepted) }

      expect(ActionMailer::Base.deliveries.sole.subject).to eq("Proposal #{proposal.number} accepted: Clinic booking system")
      delivery = EmailDelivery.sole
      expect(delivery).to have_attributes(status: "sent", subject: "Proposal #{proposal.number} accepted: Clinic booking system")
      expect(described_class.with(delivery:).accepted.message).to be_a(ActionMailer::Base::NullMail)
    end
  end
end
