FactoryBot.define do
  factory :client_organization do
    sequence(:name) { |n| "Example Client #{n} Ltd" }
    country { "NZ" }

    trait :archived do
      status { "archived" }
      archived_at { Time.current }
    end
  end
end
