# Expires every issued proposal still waiting for a decision after its expiry
# date (feature 22d), each day at 00:15 Pacific/Auckland (config/recurring.yml,
# docs/integrations.md §6.2). A proposal is open through its whole expiry date,
# so the run after midnight expires those whose date is before today. The
# review link already refuses them (Proposal#open_for_review?); expiring one
# records it and changes its status, which also kills every outstanding link.
class ProposalExpiryJob < ApplicationJob
  queue_as :low

  def perform(now: Time.current)
    today = now.to_date
    due(today).ids.each { expire(it, today, now) }
  end

  private
    def due(today) = Proposal.where(status: %w[ sent viewed ], expires_on: ...today)

    # Under the row lock the proposal is found through the same rule again, so
    # one decided or expired since the ids were read is left as it is.
    def expire(id, today, now)
      Proposal.transaction do
        proposal = due(today).lock.find_by(id: id)
        next unless proposal

        proposal.update!(status: "expired", expired_at: now)
        AuditLog.record!(action: "proposal.expired", auditable: proposal, client_organization: proposal.client_organization,
                         metadata: { "number" => proposal.number, "reason" => "expiry_date" })
      end
    end
end
