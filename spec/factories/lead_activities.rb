FactoryBot.define do
  # A note on a lead, as staff add it from the lead's detail page.
  factory :lead_activity do
    lead
    actor { association :user, :staff }
    kind { "note" }
    body { "Called back; they want a quote by Friday." }
    occurred_at { Time.current }
  end
end
