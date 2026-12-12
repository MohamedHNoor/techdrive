FactoryBot.define do
  # A lead's draft. Lines come from `items`, a list of attribute hashes built
  # through the proposal, so the model numbers them and works out the totals:
  # create(:proposal, items: [ { quantity: "1.5", unit_amount: "333.33" } ]).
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
    end

    after(:build) do |proposal, context|
      context.items.each do |attributes|
        proposal.proposal_items.build(description: "Discovery workshop", quantity: "1", unit_amount: "1000.00", **attributes)
      end
    end

    trait :for_organization do
      lead { nil }
      client_organization
    end
  end
end
