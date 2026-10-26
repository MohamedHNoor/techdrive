FactoryBot.define do
  factory :user do
    sequence(:name) { |n| "Test User #{n}" }
    sequence(:email_address) { |n| "user#{n}@example.test" }
    password { "correct-horse-battery" }
    invitation_sent_at { 1.week.ago }
    invitation_accepted_at { 1.week.ago }

    # Invited a moment ago and not yet accepted.
    trait :invited do
      invitation_sent_at { Time.current }
      invitation_accepted_at { nil }
    end

    trait :admin do
      after(:build) { |user| user.staff_membership = build(:staff_membership, user: user, role: "admin") }
    end

    trait :staff do
      after(:build) { |user| user.staff_membership = build(:staff_membership, user: user, role: "staff") }
    end

    trait :client do
      after(:build) { |user| user.organization_memberships << build(:organization_membership, user: user, role: "collaborator") }
    end

    trait :owner do
      after(:build) { |user| user.organization_memberships << build(:organization_membership, user: user, role: "owner") }
    end

    trait :deactivated do
      deactivated_at { 1.day.ago }
    end
  end
end
