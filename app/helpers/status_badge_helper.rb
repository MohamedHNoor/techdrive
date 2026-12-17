module StatusBadgeHelper
  # Status groups from docs/design-system.md §8. Later features add their statuses here.
  STATUS_BADGE_GROUPS = {
    "badge-ghost" => %w[ draft pending todo new deactivated queued inactive archived expired ],
    "badge-info" => %w[ in_progress contacted qualified proposal_sent negotiation sent viewed under_review planning invited ],
    "badge-warning" => %w[ submitted awaiting_client awaiting_approval changes_requested overdue blocked on_hold quoted ],
    "badge-success" => %w[ approved completed paid accepted won active published delivered ],
    "badge-error" => %w[ rejected lost failed voided cancelled bounced complained ],
    "badge-outline badge-info" => %w[ partially_paid partially_refunded ]
  }.freeze

  STATUS_BADGE_CLASSES = STATUS_BADGE_GROUPS.flat_map { |css, statuses| statuses.map { |status| [ status, css ] } }.to_h.freeze

  # Raises KeyError for an unmapped status so a missing mapping fails loudly.
  def status_badge_class(status)
    STATUS_BADGE_CLASSES.fetch(status.to_s)
  end

  def status_badge(status)
    render "components/status_badge", status: status
  end
end
