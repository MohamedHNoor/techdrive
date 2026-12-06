# Creates the first administrator from the console (bin/rails techdrive:create_admin).
# Refuses once any active administrator exists (docs/authorization.md §6).
class Staff::CreateFirstAdmin
  Result = Data.define(:success?, :record, :errors)

  # Serialises concurrent runs so only one can pass the "no admin yet" check.
  LOCK_KEY = 5_020_501

  def self.call(...) = new(...).call

  def initialize(name:, email_address:, password:, password_confirmation: password)
    @attributes = { name:, email_address:, password:, password_confirmation: }
  end

  def call
    User.transaction do
      User.connection.execute("SELECT pg_advisory_xact_lock(#{LOCK_KEY})")

      if StaffMembership.admin.where(deactivated_at: nil).joins(:user).merge(User.active).exists?
        return Result.new(success?: false, record: nil, errors: [ "An administrator already exists." ])
      end

      user = User.new(**@attributes, invitation_accepted_at: Time.current)
      user.build_staff_membership(role: "admin")

      if user.save
        AuditLog.record!(action: "staff.created", auditable: user, metadata: { role: "admin" })
        Result.new(success?: true, record: user, errors: [])
      else
        Result.new(success?: false, record: user, errors: user.errors.full_messages)
      end
    end
  end
end
