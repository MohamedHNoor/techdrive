# Preview at http://localhost:3000/rails/mailers/crm_mailer
class CrmMailerPreview < ActionMailer::Preview
  def follow_up_reminder
    delivery = EmailDelivery.new(mailer: "CrmMailer", action: "follow_up_reminder", recipient: "sam@example.test", record: follow_up)
    CrmMailer.with(delivery:).follow_up_reminder
  end

  private
    def follow_up
      lead = Lead.new(id: SecureRandom.uuid, contact_name: "Jordan Lee", company_name: "Harbour & Co.")
      FollowUp.new(id: SecureRandom.uuid, lead:, due_at: Time.current.change(hour: 9), note: "Send the revised quote for the booking system")
    end
end
