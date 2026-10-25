class Session < ApplicationRecord
  # Expiry rules (docs/authorization.md §6).
  ADMIN_INACTIVITY_LIMIT = 12.hours
  INACTIVITY_LIMIT = 14.days
  ABSOLUTE_LIMIT = 30.days
  ACTIVITY_INTERVAL = 1.minute

  belongs_to :user

  def expired?(now = Time.current)
    last_active_at < now - inactivity_limit || created_at < now - ABSOLUTE_LIMIT
  end

  # Writes last_active_at at most once per ACTIVITY_INTERVAL.
  def record_activity(now = Time.current)
    update_column(:last_active_at, now) if last_active_at < now - ACTIVITY_INTERVAL
  end

  def revoke!(reason:)
    transaction do
      destroy!
      AuditLog.record!(action: "session.revoked", actor: user, auditable: user, metadata: { session_id: id, reason: reason })
    end
  end

  private
    def inactivity_limit
      user.admin? ? ADMIN_INACTIVITY_LIMIT : INACTIVITY_LIMIT
    end
end
