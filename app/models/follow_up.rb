# A follow-up on a lead (docs/database-schema.md §3, feature 20): something
# one staff member will do by a due time, with an optional note. It stays
# pending until someone marks it done; it is never reopened or deleted. The
# hourly FollowUpReminderJob emails its assignee once when it falls due.
class FollowUp < ApplicationRecord
  NOTE_LENGTH = 300
  RESTORE_FIRST = "Restore this lead before changing its follow-ups.".freeze

  belongs_to :lead
  # Its presence and choice are checked on assigned_to_id below, so the form's
  # "Assigned to" field shows one message; the database requires it too.
  belongs_to :assigned_to, class_name: "User", optional: true
  belongs_to :completed_by, class_name: "User", optional: true

  # NUL characters are removed because Postgres refuses them in text.
  normalizes :note, with: ->(value) { value.delete("\0").strip.presence }
  # The timestamp type casts "infinity" and "-infinity" to an infinite Float,
  # which no validation or form can handle, so anything but a time is blank (F-46).
  normalizes :due_at, with: ->(due_at) { due_at if due_at.acts_like?(:time) }

  validates :due_at, :assigned_to_id, presence: true
  # Years 1 to 9999 only, in the app's time zone, as the form's min and max
  # also say. A crafted year outside them, such as one before 4713 BC, could
  # otherwise reach Postgres and fail there (F-42).
  validates :due_at, comparison: { greater_than_or_equal_to: -> { Time.zone.local(1) }, less_than: -> { Time.zone.local(10_000) },
                                   message: "must be a real date and time" }, allow_nil: true
  validates :note, length: { maximum: NOTE_LENGTH }
  validate :lead_current, on: :create
  # Checked only when the assignee changes, so losing access later doesn't make
  # the follow-up invalid; the reminder job checks access again instead.
  validate :assignee_can_open_lead, if: -> { will_save_change_to_assigned_to_id? && assigned_to_id.present? && lead }

  scope :pending, -> { where(completed_at: nil) }
  scope :done, -> { where.not(completed_at: nil) }
  scope :soonest_first, -> { order(:due_at, :id) }
  scope :recently_done_first, -> { order(completed_at: :desc, id: :desc) }

  def done? = completed_at.present?
  def overdue?(now = Time.current) = !done? && due_at <= now

  # Marks the follow-up done by `by`, under a row lock. Returns true when it is
  # done, including when it already was, and false with an error for an
  # archived lead.
  def complete(by:)
    with_lock do
      # The lock reloads the follow-up, so its attributes are only set from here on.
      if lead.archived?
        errors.add(:base, RESTORE_FIRST)
        next false
      end
      next true if done?

      update!(completed_at: Time.current, completed_by: by)
      true
    end
  end

  private
    def lead_current
      errors.add(:base, RESTORE_FIRST) if lead&.archived?
    end

    def assignee_can_open_lead
      errors.add(:assigned_to_id, "must be someone who can open this lead") unless lead.follow_up_assignees.exists?(id: assigned_to_id)
    end
end
