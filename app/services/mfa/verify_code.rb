# Checks an emailed sign-in code against its session (ADR-010). Returns
# :verified, :wrong, :expired or :locked.
class Mfa::VerifyCode
  def self.call(session, code)
    session.with_lock do
      result = check(session, code.to_s.delete(" "))

      if result == :verified
        session.update!(mfa_verified_at: Time.current, mfa_code_digest: nil)
        AuditLog.record!(action: "mfa.verified", actor: session.user, auditable: session.user, metadata: { session_id: session.id })
      else
        AuditLog.record!(action: "mfa.failed", actor: session.user, auditable: session.user,
          metadata: { session_id: session.id, reason: result.to_s, attempts: session.mfa_code_attempts })
      end
      result
    end
  end

  def self.check(session, code)
    return :expired if session.mfa_code_digest.nil? || session.mfa_code_sent_at < Session::MFA_CODE_LIFETIME.ago
    return :locked if session.mfa_code_attempts >= Session::MFA_MAX_ATTEMPTS

    session.increment!(:mfa_code_attempts)
    matches = code.match?(/\A\d{6}\z/) &&
      ActiveSupport::SecurityUtils.secure_compare(session.mfa_code_digest, session.mfa_digest_for(code))
    matches ? :verified : :wrong
  end
  private_class_method :check
end
