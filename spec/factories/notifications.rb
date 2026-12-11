FactoryBot.define do
  factory :notification do
    recipient factory: %i[ user staff ]
    notifiable factory: :lead
    event { "enquiry.received" }
    params { { "contact_name" => "Jordan Lee", "service_label" => "Not sure yet" } }
  end
end
