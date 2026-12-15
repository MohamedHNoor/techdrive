# Append-only record of security, commercial and financial events (ADR-012).
# Metadata must never hold secrets, passwords or tokens.
class AuditLog < ApplicationRecord
  belongs_to :actor, class_name: "User", optional: true
  belongs_to :auditable, polymorphic: true, optional: true
  belongs_to :client_organization, optional: true

  enum :actor_label, { user: "user", system: "system", stripe: "stripe", resend: "resend", recipient: "recipient" }, validate: true, prefix: :actor
  enum :visibility, { internal: "internal", client: "client" }, validate: true

  validates :action, presence: true

  def self.record!(action:, actor: nil, auditable: nil, client_organization: nil, metadata: {}, visibility: "internal",
    actor_label: actor ? "user" : "system")
    create!(action:, actor:, auditable:, client_organization:, metadata:, visibility:, actor_label:,
      ip_address: Current.ip_address, user_agent: Current.user_agent, request_id: Current.request_id)
  end

  def readonly? = persisted?
end
