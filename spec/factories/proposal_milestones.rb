FactoryBot.define do
  # Build only: milestones are saved through their proposal, which numbers them,
  # works out their amounts and checks the schedule (see the proposal factory's
  # `milestones`).
  factory :proposal_milestone do
    proposal
    title { "Deposit" }
    percentage { "100" }
  end
end
