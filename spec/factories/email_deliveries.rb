FactoryBot.define do
  factory :email_delivery do
    mailer { "EnquiryMailer" }
    action { "acknowledgement" }
    sequence(:recipient) { |n| "visitor#{n}@example.test" }
    record factory: :lead
  end
end
