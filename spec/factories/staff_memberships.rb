FactoryBot.define do
  factory :staff_membership do
    user
    role { "staff" }
  end
end
