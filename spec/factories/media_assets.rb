FactoryBot.define do
  factory :media_asset do
    sequence(:title) { |n| "Office photo #{n}" }
    alt_text { "Two people reviewing a website on a laptop" }
    file { Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/pixel.png"), "image/png") }

    trait :decorative do
      decorative { true }
      alt_text { nil }
    end
  end
end
