# An in-app notification for one user (docs/database-schema.md §4, PRD §16).
# Notifications::Notifier writes them; `params` holds display data only, copied
# when the notification is sent. Feature 19b sends enquiry.received and
# lead.assigned; the other events arrive with their features.
class Notification < ApplicationRecord
  EVENTS = %w[ lead.assigned enquiry.received project.assigned message.created milestone.submitted
               milestone.approved change_request.submitted invoice.issued payment.received invoice.overdue ].freeze

  belongs_to :recipient, class_name: "User"
  belongs_to :actor, class_name: "User", optional: true
  belongs_to :notifiable, polymorphic: true

  validates :event, inclusion: { in: EVENTS }

  scope :unread, -> { where(read_at: nil) }
  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  def unread? = read_at.nil?
end
