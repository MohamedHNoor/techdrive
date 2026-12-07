require "rails_helper"

RSpec.describe EnquiryMailer do
  include ActiveJob::TestHelper

  let(:service) { create(:service, name: "Business websites", status: "published") }
  let(:lead) do
    create(:lead, contact_name: "Jordan Lee", email: "jordan@example.test", company_name: "Harbour & Co.", country: "NZ",
                  service_choice: service.id, timeline: "asap", description: "Three clinics.\nOnline booking and payments.")
  end

  def row(action) = EmailDelivery.find_by!(record: lead, action:)
  def delivered(to) = ActionMailer::Base.deliveries.find { it.to == [ to ] }

  before do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("ADMIN_NOTIFICATION_EMAIL").and_return("studio@techdrive.test")
  end

  describe ".deliver_for" do
    it "queues both emails with a delivery row each, and hands the jobs only the rows" do
      expect { described_class.deliver_for(lead) }
        .to have_enqueued_mail(described_class, :acknowledgement).and have_enqueued_mail(described_class, :new_lead_notification)

      expect(row("acknowledgement")).to have_attributes(mailer: "EnquiryMailer", recipient: "jordan@example.test", status: "queued", attempts: 0)
      expect(row("new_lead_notification")).to have_attributes(recipient: "studio@techdrive.test", status: "queued", attempts: 0)
      expect(enqueued_jobs.map { it["arguments"] }.inspect).not_to include("jordan@example.test", "Jordan Lee", "Three clinics", lead.id)
    end

    it "sends both and marks each row sent" do
      freeze_time do
        perform_enqueued_jobs { described_class.deliver_for(lead) }

        expect(ActionMailer::Base.deliveries.map(&:to)).to contain_exactly([ "jordan@example.test" ], [ "studio@techdrive.test" ])
        expect(row("acknowledgement")).to have_attributes(status: "sent", sent_at: Time.current, attempts: 1,
          subject: "We've received your enquiry", provider_message_id: nil, error_class: nil)
        expect(row("new_lead_notification")).to have_attributes(status: "sent", subject: "New enquiry from Jordan Lee")
      end
    end

    it "notifies a placeholder inbox outside production when none is set" do
      allow(ENV).to receive(:[]).with("ADMIN_NOTIFICATION_EMAIL").and_return(nil)

      described_class.deliver_for(lead)

      expect(row("new_lead_notification").recipient).to eq("admin@example.test")
    end
  end

  it "sends nothing again for a row that is already sent or failed" do
    %w[ sent failed ].each do |status|
      delivery = create(:email_delivery, record: lead, status:, attempts: 1)

      expect { described_class.with(delivery:).acknowledgement.deliver_now }.not_to change(ActionMailer::Base.deliveries, :size)
      expect(delivery.reload).to have_attributes(status:, attempts: 1, sent_at: nil)
    end
  end

  describe "through Resend" do
    let!(:resend) do
      stub_request(:post, "https://api.resend.com/emails")
        .to_return(status: 200, body: { id: "4ef9a417-02e9-4d39-ad75-9611e0fcc33c" }.to_json, headers: { "Content-Type" => "application/json" })
    end

    before do
      allow(described_class).to receive(:delivery_method).and_return(:resend)
      allow(Resend).to receive(:api_key).and_return("re_test_key")
    end

    it "stores the Resend email id and sends the row's idempotency key" do
      delivery = described_class.deliver_tracked_later(:acknowledgement, to: lead.email, record: lead)

      perform_enqueued_jobs

      expect(delivery.reload).to have_attributes(status: "sent", provider_message_id: "4ef9a417-02e9-4d39-ad75-9611e0fcc33c")
      expect(resend.with(headers: { "Idempotency-Key" => "email-delivery/#{delivery.id}" })).to have_been_requested.once
      expect(a_request(:post, "https://api.resend.com/emails").with { JSON.parse(it.body)["to"] == [ "jordan@example.test" ] })
        .to have_been_made
    end
  end

  describe "#acknowledgement" do
    let(:mail) { described_class.with(delivery: create(:email_delivery, record: lead, recipient: lead.email)).acknowledgement }

    it "thanks the visitor and lists only answers picked from lists" do
      expect(mail.to).to eq([ "jordan@example.test" ])
      expect(mail.subject).to eq("We've received your enquiry")
      [ mail.text_part, mail.html_part ].each do |part|
        body = part.body.to_s
        expect(body).to include("We've received your enquiry", "Business websites", "As soon as possible",
          "If you didn't send this enquiry, you can ignore this email.")
        expect(body).not_to include("Jordan", "Harbour", "Three clinics")
      end
    end
  end

  describe "#new_lead_notification" do
    let(:delivery) { create(:email_delivery, record: lead, action: "new_lead_notification", recipient: "studio@techdrive.test") }
    let(:mail) { described_class.with(delivery:).new_lead_notification }

    it "lists the enquiry and links to it in the admin area" do
      expect(mail.to).to eq([ "studio@techdrive.test" ])
      expect(mail.subject).to eq("New enquiry from Jordan Lee")
      [ mail.text_part, mail.html_part ].each do |part|
        expect(part.body.to_s).to include("Jordan Lee", "jordan@example.test", "Harbour &", "New Zealand", "Business websites",
          "As soon as possible", "Three clinics.", "Online booking and payments.", "http://example.com/admin/enquiries/#{lead.id}")
      end
    end

    it "says when no company was given" do
      lead.update!(company_name: "")

      expect(mail.text_part.body.to_s).to include("Company: Not given")
    end

    it "keeps a crafted name to one subject line with no extra headers" do
      lead.update_columns(contact_name: "Jordan\r\nBcc: someone@example.test")

      expect(mail.subject).to eq("New enquiry from Jordan Bcc: someone@example.test")
      expect(mail.bcc).to be_nil
      expect(mail.header.to_s).not_to match(/^Bcc:/i)
    end

    it "escapes the description in the HTML part" do
      lead.update_columns(description: %(<a href="https://spam.test">Win</a> <script>alert(1)</script>))

      html = mail.html_part.body.to_s
      expect(html).not_to include("<script", %(<a href="https://spam.test">))
      expect(html).to include("&lt;script&gt;alert(1)&lt;/script&gt;")
    end
  end

  it "keeps the message out of a debug log while still sending it (F-18)" do
    io = StringIO.new
    original = ActionMailer::Base.logger
    ActionMailer::Base.logger = ActiveSupport::BroadcastLogger.new(ActiveSupport::Logger.new(io, level: :debug))

    perform_enqueued_jobs { described_class.deliver_for(lead) }

    expect(ActionMailer::Base.deliveries.size).to eq(2)
    expect(io.string).not_to include("Three clinics", "jordan@example.test")
  ensure
    ActionMailer::Base.logger = original
  end
end
