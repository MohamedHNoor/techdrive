# Preview at http://localhost:3000/rails/mailers/enquiry_mailer
class EnquiryMailerPreview < ActionMailer::Preview
  def acknowledgement = EnquiryMailer.with(delivery: delivery("acknowledgement", "jordan@example.test")).acknowledgement

  def new_lead_notification
    EnquiryMailer.with(delivery: delivery("new_lead_notification", "admin@example.test")).new_lead_notification
  end

  private
    def delivery(action, recipient) = EmailDelivery.new(mailer: "EnquiryMailer", action:, recipient:, record: lead)

    def lead
      Lead.new(id: SecureRandom.uuid, contact_name: "Jordan Lee", email: "jordan@example.test", company_name: "Harbour & Co.",
               country: "NZ", service_label: "Business websites", timeline: "1_3_months", created_at: Time.current,
               description: "We need a booking system for our three clinics.\nPatients should book and pay online.")
    end
end
