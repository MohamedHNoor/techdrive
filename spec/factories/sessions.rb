FactoryBot.define do
  factory :session do
    user
    last_active_at { Time.current }
    ip_address { "127.0.0.1" }
    user_agent { "RSpec" }

    trait :mfa_verified do
      mfa_verified_at { Time.current }
    end
  end
end
