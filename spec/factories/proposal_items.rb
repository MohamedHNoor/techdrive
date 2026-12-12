FactoryBot.define do
  # Build only: lines are saved through their proposal, which numbers them and
  # keeps its totals in step (see the proposal factory's `items`).
  factory :proposal_item do
    proposal
    description { "Discovery workshop" }
    quantity { "1" }
    unit_amount { "1000.00" }
  end
end
