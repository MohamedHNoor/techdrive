FactoryBot.define do
  factory :organization_membership do
    user
    client_organization
    role { "collaborator" }
  end
end
