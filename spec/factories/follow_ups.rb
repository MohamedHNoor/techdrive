FactoryBot.define do
  # Due tomorrow, for the lead's assignee, or for an administrator when the lead has none.
  factory :follow_up do
    lead
    assigned_to { lead.assigned_to || association(:user, :admin, strategy: :create) }
    due_at { 1.day.from_now }
    note { "Call about the clinic booking system" }

    trait :done do
      completed_at { 1.hour.ago }
      completed_by { assigned_to }
    end
  end
end
