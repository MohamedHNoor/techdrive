FactoryBot.define do
  factory :page do
    sequence(:slug) { |n| "test-page-#{n}" }
    sequence(:title) { |n| "Test page #{n}" }
    system { true }
  end

  factory :page_section do
    page
    kind { "intro" }
    heading { "About the agency" }
  end

  factory :navigation_link do
    location { "header" }
    sequence(:label) { |n| "Link #{n}" }
    sequence(:url) { |n| "/link-#{n}" }
  end
end
