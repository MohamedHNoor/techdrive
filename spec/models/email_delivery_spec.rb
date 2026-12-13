require "rails_helper"

RSpec.describe EmailDelivery do
  it "starts queued with no attempts" do
    delivery = create(:email_delivery)

    expect(delivery).to have_attributes(status: "queued", attempts: 0, provider_message_id: nil)
    expect(delivery.record).to be_a(Lead)
  end

  it "needs a mailer, an action and a recipient" do
    delivery = build(:email_delivery, mailer: "", action: "", recipient: "")

    expect(delivery).not_to be_valid
    expect(delivery.errors.attribute_names).to include(:mailer, :action, :recipient)
  end

  it "refuses an unknown status and negative attempts" do
    expect(build(:email_delivery, status: "opened")).not_to be_valid
    expect(build(:email_delivery, attempts: -1)).not_to be_valid
  end

  it "may be about no record" do
    expect(create(:email_delivery, record: nil)).to be_persisted
  end

  it "keeps only the first 1,000 characters of an error message" do
    delivery = create(:email_delivery, error_message: "x" * 1_500)

    expect(delivery.error_message.length).to eq(1_000)
  end

  it "names the enquiry emails, follow-up reminders and issued proposals, and falls back to the mailer and action" do
    expect(build(:email_delivery, action: "acknowledgement").display_name).to eq("Enquiry acknowledgement")
    expect(build(:email_delivery, action: "new_lead_notification").display_name).to eq("New enquiry notification")
    expect(build(:email_delivery, mailer: "CrmMailer", action: "follow_up_reminder").display_name).to eq("Follow-up reminder")
    expect(build(:email_delivery, mailer: "ProposalMailer", action: "issued").display_name).to eq("Proposal issued")
    expect(build(:email_delivery, mailer: "OtherMailer", action: "other").display_name).to eq("OtherMailer#other")
  end

  it "lists the newest first" do
    older = create(:email_delivery, created_at: 2.hours.ago)
    newer = create(:email_delivery, created_at: 1.hour.ago)

    expect(described_class.newest_first).to eq([ newer, older ])
  end

  describe "database rules" do
    let(:delivery) { create(:email_delivery) }

    it "rejects an unknown status" do
      expect { delivery.update_columns(status: "opened") }.to raise_error(ActiveRecord::StatementInvalid, /email_deliveries_status_check/)
    end

    it "rejects negative attempts" do
      expect { delivery.update_columns(attempts: -1) }.to raise_error(ActiveRecord::StatementInvalid, /email_deliveries_attempts_check/)
    end

    it "keeps each provider message id unique, while many rows may have none" do
      create(:email_delivery, provider_message_id: "re_1")
      create(:email_delivery)
      create(:email_delivery)

      expect { create(:email_delivery, provider_message_id: "re_1") }.to raise_error(ActiveRecord::RecordNotUnique)
    end
  end
end
