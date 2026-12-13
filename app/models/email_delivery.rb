# One tracked email (docs/database-schema.md §3, ADR-018): who it went to, what
# it was about and how its delivery went. TracksDelivery creates and updates
# the rows; administrators read them in the email log.
class EmailDelivery < ApplicationRecord
  STATUSES = %w[ queued sent delivered bounced complained failed ].freeze
  ERROR_MESSAGE_LIMIT = 1_000
  NAMES = { "EnquiryMailer#acknowledgement" => "Enquiry acknowledgement",
            "EnquiryMailer#new_lead_notification" => "New enquiry notification",
            "CrmMailer#follow_up_reminder" => "Follow-up reminder",
            "ProposalMailer#issued" => "Proposal issued" }.freeze

  belongs_to :record, polymorphic: true, optional: true

  enum :status, STATUSES.index_by(&:itself), validate: true

  normalizes :error_message, with: ->(message) { message.truncate(ERROR_MESSAGE_LIMIT) }

  validates :mailer, :action, :recipient, presence: true
  validates :attempts, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  scope :newest_first, -> { order(created_at: :desc) }

  def display_name = NAMES.fetch("#{mailer}##{action}") { "#{mailer}##{action}" }

  def record_error!(error) = update!(error_class: error.class.name, error_message: error.message)

  def mark_failed!(error)
    update!(status: "failed", failed_at: Time.current, error_class: error.class.name, error_message: error.message)
  end
end
