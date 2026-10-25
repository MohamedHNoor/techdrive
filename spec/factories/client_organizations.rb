FactoryBot.define do
  factory :client_organization do
    sequence(:name) { |n| "Example Client #{n} Ltd" }
    country { "NZ" }
  end
end
