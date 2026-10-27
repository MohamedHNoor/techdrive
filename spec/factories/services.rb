FactoryBot.define do
  factory :service do
    sequence(:name) { |n| "Service #{n}" }
    summary { "Fast, accessible websites for growing businesses." }
    description { "<p>We plan, design and build the site with you.</p>" }

    trait :with_image do
      image { Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/pixel.png"), "image/png") }
      image_alt { "A laptop showing a website" }
    end
  end
end
