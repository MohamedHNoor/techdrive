FactoryBot.define do
  factory :user do
    sequence(:name) { |n| "Test User #{n}" }
    sequence(:email_address) { |n| "user#{n}@example.test" }
    password { "correct-horse-battery" }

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
