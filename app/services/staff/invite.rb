# Invites a new staff member (docs/authorization.md §2, §6): creates the user
# with an unusable random password and a staff membership with a job role
# (never admin), records the audit
# events, then emails the invitation link once the records are committed.
# Also the invite form's model, so each error sits on the field that caused it.
class Staff::Invite
  include ActiveModel::Model
  include ActiveModel::Attributes

  USER_ATTRIBUTES = %i[ name email_address ].freeze
  MEMBERSHIP_ATTRIBUTES = [ :role, :job_title, *User::STAFF_FLAGS.map { :"can_#{it}" } ].freeze

  attribute :name, :string
  attribute :email_address, :string
  attribute :role, :string, default: "staff"
  attribute :job_title, :string
  User::STAFF_FLAGS.each { attribute :"can_#{it}", :boolean, default: false }

  attr_reader :user

  def self.model_name = ActiveModel::Name.new(self, nil, "StaffMember")

  # Returns true once the invitation is saved and its email enqueued.
  def save(invited_by:)
    build_records
    return false unless records_valid?

    User.transaction do
      @user.save!
      AuditLog.record!(action: "staff.created", actor: invited_by, auditable: @user,
        metadata: { role: role, flags: User::STAFF_FLAGS.select { public_send(:"can_#{it}") } })
      AuditLog.record!(action: "user.invited", actor: invited_by, auditable: @user)
    end

    InvitationMailer.staff_invitation(@user, invited_by: invited_by).deliver_later
    true
  rescue ActiveRecord::RecordNotUnique
    # Another request took the address between the check and the insert.
    errors.add(:email_address, :taken)
    false
  end

  private
    def build_records
      @user = User.new(**attributes.symbolize_keys.slice(*USER_ATTRIBUTES),
        password: SecureRandom.base58(32), invitation_sent_at: Time.current)
      @user.build_staff_membership(**attributes.symbolize_keys.slice(*MEMBERSHIP_ATTRIBUTES))
    end

    def records_valid?
      @user.validate
      # The staff_management context refuses the admin role.
      @user.staff_membership.validate(:staff_management)
      @user.errors.each { |error| errors.import(error) if USER_ATTRIBUTES.include?(error.attribute) }
      @user.staff_membership.errors.each { |error| errors.import(error) unless error.attribute == :user }
      errors.empty?
    end
end
