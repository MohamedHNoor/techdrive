# The two emails about a new website enquiry (PRD §4.5): an acknowledgement to
# the visitor and a notification to the agency inbox.
class EnquiryMailer < ApplicationMailer
  include TracksDelivery

  def self.deliver_for(lead)
    deliver_tracked_later(:acknowledgement, to: lead.email, record: lead)
    deliver_tracked_later(:new_lead_notification, to: admin_notification_email, record: lead)
  end

  # Production refuses to boot without it (config/environments/production.rb).
  def self.admin_notification_email = ENV["ADMIN_NOTIFICATION_EMAIL"].presence || "admin@example.test"

  # Anyone can type any address into the public form, so this email carries no
  # text the sender wrote, only answers picked from lists. Otherwise it could
  # relay spam from the agency's domain.
  def acknowledgement
    @lead = delivery.record
    tracked_mail subject: "We've received your enquiry"
  end

  def new_lead_notification
    @lead = delivery.record
    tracked_mail subject: "New enquiry from #{@lead.contact_name.squish.truncate(80)}"
  end
end
