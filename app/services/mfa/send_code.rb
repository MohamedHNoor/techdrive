# Emails a new 6-digit sign-in code for an administrator's session (ADR-010).
# The new code replaces any earlier one and resets the attempt count.
class Mfa::SendCode
  def self.call(session)
    code = format("%06d", SecureRandom.random_number(1_000_000))

    session.transaction do
      session.update!(mfa_code_digest: session.mfa_digest_for(code), mfa_code_sent_at: Time.current, mfa_code_attempts: 0)
      AuditLog.record!(action: "mfa.code_sent", actor: session.user, auditable: session.user, metadata: { session_id: session.id })
    end

    # Sent straight away, so sign-in never waits on the job queue.
    MfaMailer.code(session.user, code).deliver_now
  end
end
