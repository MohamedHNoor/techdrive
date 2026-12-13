require "rails_helper"

RSpec.describe "Admin email log", type: :request do
  def html = Nokogiri::HTML(response.body)
  def sidebar_labels = html.css("#app-sidebar a").map { it.text.squish }
  def cards = html.css("ul[aria-label='Emails'] > li")
  def fields(card) = card.css("dl > div").to_h { [ it.at("dt").text.squish, it.at("dd").text.squish ] }

  let(:lead) { create(:lead) }

  context "as an administrator" do
    before { sign_in_as(world.admin) }

    it "lists every email newest first, with its status, recipient, times, attempts and enquiry" do
      travel_to Time.zone.local(2026, 12, 7, 9, 0) do
        create(:email_delivery, record: lead, action: "new_lead_notification", recipient: "studio@techdrive.test",
                                status: "failed", attempts: 5, failed_at: Time.zone.local(2026, 12, 7, 9, 20),
                                error_class: "Net::OpenTimeout", error_message: "execution expired")
      end
      travel_to Time.zone.local(2026, 12, 7, 14, 30) do
        create(:email_delivery, record: lead, recipient: "jordan@example.test", status: "sent", attempts: 1,
                                sent_at: Time.zone.local(2026, 12, 7, 14, 31))
      end
      create(:email_delivery, record: nil, mailer: "OtherMailer", action: "other", created_at: 1.year.ago)

      get admin_email_deliveries_path

      expect(response).to have_http_status(:ok)
      expect(html.at("main h1 + p").text).to eq("Emails about enquiries, follow-ups and proposals, newest first.")
      expect(cards.map { it.at("h2").text }).to eq([ "Enquiry acknowledgement", "New enquiry notification", "OtherMailer#other" ])

      sent, failed, other = cards.to_a
      expect(sent.at(".badge").text).to eq("Sent")
      expect(fields(sent)).to eq("To" => "jordan@example.test", "Queued" => "7 December 2026, 2:30 PM",
                                 "Sent" => "7 December 2026, 2:31 PM", "Attempts" => "1")
      expect(sent.at("a[href]")["href"]).to eq(admin_enquiry_path(lead))

      expect(failed.at(".badge").text).to eq("Failed")
      expect(fields(failed)).to include("Failed" => "7 December 2026, 9:20 AM", "Attempts" => "5",
                                        "Error" => "Net::OpenTimeout: execution expired")

      expect(other.at(".badge").text).to eq("Queued")
      expect(fields(other)).to include("Sent" => "Not yet")
      expect(other.at("a[href]")).to be_nil

      expect(sidebar_labels).to include("Email log")
      expect(html.at("#app-sidebar a[aria-current='page']").text.squish).to eq("Email log")
    end

    it "names a follow-up reminder, without a link to its follow-up" do
      follow_up = create(:follow_up, lead: lead)
      create(:email_delivery, record: follow_up, mailer: "CrmMailer", action: "follow_up_reminder", recipient: "avery@example.test")

      get admin_email_deliveries_path

      expect(cards.sole.at("h2").text).to eq("Follow-up reminder")
      expect(fields(cards.sole)).to include("To" => "avery@example.test")
      expect(cards.sole.at("a[href]")).to be_nil
    end

    it "names an issued proposal's email, without a link to its proposal" do
      proposal = create(:proposal, :issued)
      create(:email_delivery, record: proposal, mailer: "ProposalMailer", action: "issued", recipient: "aroha@example.test")

      get admin_email_deliveries_path

      expect(cards.sole.at("h2").text).to eq("Proposal issued")
      expect(fields(cards.sole)).to include("To" => "aroha@example.test")
      expect(cards.sole.at("a[href]")).to be_nil
    end

    it "shows the last error of an email that is still being retried" do
      create(:email_delivery, attempts: 2, error_class: "Resend::Error::InternalServerError", error_message: "Internal error")

      get admin_email_deliveries_path

      expect(fields(cards.first)).to include("Last error" => "Resend::Error::InternalServerError: Internal error")
    end

    it "escapes the recipient and the error message" do
      create(:email_delivery, recipient: "<script>alert(1)</script>@example.test", status: "failed",
                              error_class: "Resend::Error", error_message: "<img src=x onerror=alert(2)>")

      get admin_email_deliveries_path

      expect(response.body).not_to include("<script>alert(1)", "<img src=x")
      expect(fields(cards.first)).to include("To" => "<script>alert(1)</script>@example.test",
                                             "Error" => "Resend::Error: <img src=x onerror=alert(2)>")
    end

    it "says so when there are no emails" do
      get admin_email_deliveries_path

      expect(cards).to be_empty
      expect(html.css("main h2").map(&:text)).to eq([ "No emails yet" ])
      expect(html.at("main").text.squish).to include("Emails about enquiries, follow-ups and proposals appear here once they are queued.")
    end
  end

  it "refuses staff with every flag, and keeps the log out of their sidebar" do
    flags = StaffMembership.column_names.grep(/\Acan_/).index_with(true)
    staff = create(:user, email_address: "all.flags@example.test").tap { create(:staff_membership, user: it, **flags) }
    sign_in_as(staff)

    get admin_email_deliveries_path
    expect(response).to have_http_status(:forbidden)

    get admin_enquiries_path
    expect(sidebar_labels).to include("Enquiries")
    expect(sidebar_labels).not_to include("Email log")
  end
end
