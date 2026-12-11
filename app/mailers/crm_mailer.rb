# CRM emails to staff (docs/integrations.md §3). Feature 20 sends follow-up
# reminders; FollowUpReminderJob decides who gets one and when.
class CrmMailer < ApplicationMailer
  include TracksDelivery

  # Only staff who can open the lead get this, so it may show the lead's name
  # and the note a colleague wrote.
  def self.deliver_follow_up_reminder(follow_up)
    deliver_tracked_later(:follow_up_reminder, to: follow_up.assigned_to.email_address, record: follow_up)
  end

  def follow_up_reminder
    @follow_up = delivery.record
    @lead = @follow_up.lead
    tracked_mail subject: "Follow-up due: #{@lead.contact_name.squish.truncate(80)}"
  end
end
