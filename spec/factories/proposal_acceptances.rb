FactoryBot.define do
  # The decision row alone, for an issued proposal: an acceptance with the box
  # ticked unless :rejected. It doesn't move the proposal; the proposal's
  # :accepted and :rejected traits do both.
  factory :proposal_acceptance do
    proposal factory: %i[ proposal viewed ]
    decision { "accepted" }
    signer_name { proposal.recipient_name }
    signer_email { proposal.recipient_email }
    terms_accepted { true }
    snapshot_digest { proposal.snapshot_digest }
    ip_address { "203.0.113.7" }
    user_agent { "Mozilla/5.0 (test)" }
    decided_at { Time.current }

    trait :rejected do
      decision { "rejected" }
      terms_accepted { nil }
      reason { "The budget moved to next year." }
    end
  end
end
