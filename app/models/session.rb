class Session < ApplicationRecord
  # Expiry rules (docs/authorization.md §6).
  ADMIN_INACTIVITY_LIMIT = 12.hours
  INACTIVITY_LIMIT = 14.days
  ABSOLUTE_LIMIT = 30.days
  ACTIVITY_INTERVAL = 1.minute
  # Administrator MFA by emailed code (ADR-010).
  MFA_CODE_LIFETIME = 10.minutes
  MFA_MAX_ATTEMPTS = 5

  belongs_to :user

  def expired?(now = Time.current)
    last_active_at < now - inactivity_limit || created_at < now - ABSOLUTE_LIMIT
  end

  # Writes last_active_at at most once per ACTIVITY_INTERVAL.
  def record_activity(now = Time.current)
    update_column(:last_active_at, now) if last_active_at < now - ACTIVITY_INTERVAL
  end

  def mfa_required? = user.admin?
  def mfa_pending? = mfa_required? && mfa_verified_at.nil?

  # HMAC of an emailed code, bound to this session; only the digest is stored.
  def mfa_digest_for(code)
    OpenSSL::HMAC.hexdigest("SHA256", self.class.mfa_key, "#{id}:#{code}")
  end

  def self.mfa_key = @mfa_key ||= Rails.application.key_generator.generate_key("mfa code", 32)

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
