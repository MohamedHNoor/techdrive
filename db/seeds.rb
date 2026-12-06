# Development data only: clearly fictional people on example.test. Production
# administrators are created with bin/rails techdrive:create_admin (ADR-009).
return unless Rails.env.development?

DEVELOPMENT_PASSWORD = "development-only-password"

{
  "admin@example.test" => { name: "Avery Admin", role: "admin" },
  "staff@example.test" => { name: "Sam Staff", role: "staff" }
}.each do |email_address, attributes|
  user = User.find_or_create_by!(email_address: email_address) do |new_user|
    new_user.name = attributes[:name]
    new_user.password = DEVELOPMENT_PASSWORD
    new_user.invitation_accepted_at = Time.current
  end
  StaffMembership.find_or_create_by!(user: user) { |membership| membership.role = attributes[:role] }
end

organization = ClientOrganization.find_or_create_by!(name: "Example Client Ltd") { |new_organization| new_organization.country = "NZ" }
client = User.find_or_create_by!(email_address: "client@example.test") do |new_user|
  new_user.name = "Casey Client"
  new_user.password = DEVELOPMENT_PASSWORD
  new_user.invitation_accepted_at = Time.current
end
OrganizationMembership.find_or_create_by!(user: client, client_organization: organization) { |membership| membership.role = "owner" }

SiteSetting.instance
Page.ensure_system_pages!
Service.seed_defaults!

puts "Seeded admin@example.test, staff@example.test and client@example.test (password: #{DEVELOPMENT_PASSWORD})."
