require "rails_helper"

RSpec.describe CrmMailer do
  include ActiveJob::TestHelper

  let(:lead) { create(:lead, contact_name: "Jordan Lee", company_name: "Harbour & Co.").tap { it.assign(world.staff_sam, by: world.admin) } }
  let(:follow_up) do
    create(:follow_up, lead: lead, assigned_to: world.staff_sam, due_at: Time.zone.local(2026, 12, 15, 9, 30), note: "Send the revised quote")
  end

  describe ".deliver_follow_up_reminder" do
    it "queues the reminder to the assignee with a delivery row, and hands the job only the row" do
      expect { described_class.deliver_follow_up_reminder(follow_up) }.to have_enqueued_mail(described_class, :follow_up_reminder)

      expect(EmailDelivery.sole).to have_attributes(mailer: "CrmMailer", action: "follow_up_reminder", record: follow_up,
                                                    recipient: world.staff_sam.email_address, status: "queued")
      expect(enqueued_jobs.map { it["arguments"] }.inspect).not_to include("Jordan Lee", "revised quote", world.staff_sam.email_address)
    end

    it "sends it and marks the row sent" do
      freeze_time do
        perform_enqueued_jobs { described_class.deliver_follow_up_reminder(follow_up) }

        expect(ActionMailer::Base.deliveries.sole.to).to eq([ world.staff_sam.email_address ])
        expect(EmailDelivery.sole).to have_attributes(status: "sent", sent_at: Time.current, attempts: 1, subject: "Follow-up due: Jordan Lee")
      end
    end
  end

  describe "#follow_up_reminder" do
    let(:delivery) do
      create(:email_delivery, mailer: "CrmMailer", action: "follow_up_reminder", record: follow_up, recipient: world.staff_sam.email_address)
    end
    let(:mail) { described_class.with(delivery:).follow_up_reminder }

    it "says who, when and why, and links to the lead's follow-ups" do
      expect(mail.to).to eq([ world.staff_sam.email_address ])
      expect(mail.subject).to eq("Follow-up due: Jordan Lee")
      [ mail.text_part, mail.html_part ].each do |part|
        expect(part.body.to_s).to include("Jordan Lee", "Harbour &", "15 December 2026, 9:30 AM", "Send the revised quote",
                                          "http://example.com/admin/leads/#{lead.id}#follow-ups")
      end
    end

    it "leaves out the company and the note when there are none" do
      lead.update!(company_name: "")
      follow_up.update!(note: "")

      [ mail.text_part, mail.html_part ].each do |part|
        expect(part.body.to_s).not_to include("(", "Note:")
      end
    end

    it "keeps a crafted name to one subject line, shortened" do
      lead.update_columns(contact_name: "Jordan\r\nBcc: someone@example.test #{"x" * 100}")

      expect(mail.subject).to start_with("Follow-up due: Jordan Bcc: someone@example.test x").and end_with("...")
      expect(mail.subject.length).to eq("Follow-up due: ".length + 80)
      expect(mail.bcc).to be_nil
    end

    it "escapes the note and the name in the HTML part" do
      lead.update_columns(contact_name: "<b>Jordan</b>")
      follow_up.update_columns(note: %(<a href="https://spam.test">Win</a>))

      html = mail.html_part.body.to_s
      expect(html).not_to include("<b>Jordan", %(<a href="https://spam.test">))
      expect(html).to include("&lt;b&gt;Jordan&lt;/b&gt;", "&lt;a href=")
    end
  end
end
