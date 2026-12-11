require "rails_helper"

RSpec.describe Notification do
  it "needs a known event, a recipient and something it is about" do
    notification = build(:notification, event: "lead.deleted", recipient: nil, notifiable: nil)

    expect(notification).not_to be_valid
    expect(notification.errors.attribute_names).to contain_exactly(:event, :recipient, :notifiable)
    expect(build(:notification, event: "lead.assigned", actor: world.staff_leads)).to be_valid
  end

  it "lists unread notifications, and every one newest first" do
    old = create(:notification, created_at: 2.days.ago, read_at: 1.day.ago)
    recent = create(:notification, created_at: 1.hour.ago)

    expect(Notification.unread).to contain_exactly(recent)
    expect(Notification.newest_first).to eq([ recent, old ])
    expect(recent).to be_unread
    expect(old).not_to be_unread
  end

  describe "database rules" do
    it "refuses an unknown event" do
      notification = create(:notification)

      expect { notification.update_columns(event: "lead.deleted") }
        .to raise_error(ActiveRecord::StatementInvalid, /notifications_event_check/)
    end

    it "goes with its recipient" do
      recipient = create(:user)
      create(:notification, recipient: recipient)

      expect { User.where(id: recipient.id).delete_all }.to change(Notification, :count).by(-1)
    end
  end
end
