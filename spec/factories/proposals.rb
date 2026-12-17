FactoryBot.define do
  # A lead's draft. Lines come from `items`, a list of attribute hashes built
  # through the proposal, so the model numbers them and works out the totals:
  # create(:proposal, items: [ { quantity: "1.5", unit_amount: "333.33" } ]).
  # Milestones come from `milestones` the same way, split by percentage unless
  # milestone_split is "amount":
  # create(:proposal, items: [ {} ], milestones: [ { percentage: "30" }, { percentage: "70" } ]).
  factory :proposal do
    lead
    created_by factory: %i[ user admin ]
    title { "Clinic booking system" }
    recipient_name { "Jordan Lee" }
    sequence(:recipient_email) { |n| "recipient#{n}@example.test" }
    billing_model { "fixed_price" }
    currency { "NZD" }

    transient do
      items { [] }
      milestones { [] }
    end

    after(:build) do |proposal, context|
      context.items.each do |attributes|
        proposal.proposal_items.build(description: "Discovery workshop", quantity: "1", unit_amount: "1000.00", **attributes)
      end
      context.milestones.each.with_index(1) do |attributes, number|
        proposal.proposal_milestones.build(title: "Milestone #{number}", **attributes)
      end
    end

    trait :for_organization do
      lead { nil }
      client_organization
    end

    # Issued the way Crm::ProposalIssuance does it, without the audit row,
    # timeline entry or job: a number (from a test-only year, so it never meets
    # one the allocator hands out), the issue time, and the snapshot with its digest.
    trait :issued do
      expires_on { Date.current + 30 }
      items { [ {} ] }

      after(:create) do |proposal|
        proposal.assign_attributes(number: FactoryBot.generate(:proposal_number), status: "sent", issued_at: Time.current)
        proposal.snapshot = ProposalSnapshot.build(proposal)
        proposal.snapshot_digest = ProposalSnapshot.digest(proposal.snapshot)
        proposal.save!
      end
    end

    # Opened by the recipient through the review link, without the audit row.
    trait :viewed do
      issued

      after(:create) { |proposal| proposal.update!(status: "viewed", first_viewed_at: Time.current) }
    end

    # Decided by the recipient, with the decision row, without the audit row or email.
    trait :accepted do
      viewed

      after(:create) do |proposal|
        create(:proposal_acceptance, proposal:)
        proposal.update!(status: "accepted", accepted_at: Time.current)
      end
    end

    trait :rejected do
      viewed

      after(:create) do |proposal|
        create(:proposal_acceptance, :rejected, proposal:)
        proposal.update!(status: "rejected", rejected_at: Time.current)
      end
    end

    # Past its expiry date with no decision, without the audit row.
    trait :expired do
      issued

      after(:create) { |proposal| proposal.update!(status: "expired", expired_at: Time.current) }
    end
  end

  sequence(:proposal_number) { |n| format("PRO-2000-%04d", n) }
end
