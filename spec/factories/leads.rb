FactoryBot.define do
  # A website enquiry, as the /contact form creates it.
  factory :lead do
    contact_name { "Jordan Lee" }
    sequence(:email) { |n| "jordan#{n}@example.test" }
    company_name { "Harbour & Co." }
    country { "NZ" }
    service_choice { Lead::NOT_SURE }
    timeline { "1_3_months" }
    description { "We need a booking system for our three clinics." }
    source { "website" }
    consent { true }

    trait :lost do
      stage { "lost" }
      lost_reason { "Chose another agency" }
    end

    trait :assigned do
      assigned_to factory: %i[ user staff ]
    end

    trait :won do
      stage { "won" }
    end

    # Converted the way Crm::LeadConversion leaves it, without the contact,
    # timeline entry or audit row (feature 23).
    trait :converted do
      won
      client_organization
      converted_by factory: %i[ user admin ]
      converted_at { Time.current }
    end
  end
end
