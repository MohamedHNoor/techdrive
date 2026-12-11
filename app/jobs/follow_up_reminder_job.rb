# Emails each follow-up's assignee once, at the first hourly run at or after
# its due time (config/recurring.yml, docs/integrations.md §6). Who gets it is
# worked out now: an assignee who can no longer open the lead, or a lead that
# was archived, is skipped and checked again on the next run.
class FollowUpReminderJob < ApplicationJob
  queue_as :low

  def perform(now: Time.current)
    due(now).ids.each { remind(it, now) }
  end

  private
    def due(now) = FollowUp.pending.where(reminder_sent_at: nil, due_at: ..now, lead: Lead.current)

    # The claim is made under a row lock, so two runs can't both send it, and
    # it commits before the email is queued, so a crash in between loses the
    # reminder rather than sending it twice.
    def remind(id, now)
      follow_up = FollowUp.transaction do
        claimed = due(now).lock.find_by(id: id)
        next unless claimed && claimed.lead.follow_up_assignees.exists?(id: claimed.assigned_to_id)

        claimed.update!(reminder_sent_at: now)
        claimed
      end

      CrmMailer.deliver_follow_up_reminder(follow_up) if follow_up
    end
end
