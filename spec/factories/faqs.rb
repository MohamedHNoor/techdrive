FactoryBot.define do
  factory :faq do
    sequence(:question) { |n| "Question #{n}?" }
    answer { "<p>A short, useful answer.</p>" }
  end
end
