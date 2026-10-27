# Deletes expired sessions (Session#expired?) every day (config/recurring.yml).
# Each session is checked with the same rules sign-in uses, so an admin's
# 12-hour limit and everyone's 14-day and 30-day limits all apply.
class SessionCleanupJob < ApplicationJob
  BATCH_SIZE = 1_000

  def perform(now: Time.current)
    candidates = Session.where(last_active_at: ...now - Session::ADMIN_INACTIVITY_LIMIT)
      .or(Session.where(created_at: ...now - Session::ABSOLUTE_LIMIT))

    candidates.in_batches(of: BATCH_SIZE) do |batch|
      expired = batch.preload(user: :staff_membership).select { it.expired?(now) }
      Session.where(id: expired.map(&:id)).delete_all if expired.any?
    end
  end
end
