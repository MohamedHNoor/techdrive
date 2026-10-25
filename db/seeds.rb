# Development data only: clearly fictional people on example.test. Production
# administrators are created with bin/rails nodeva:create_admin (ADR-009).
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

puts "Seeded admin@example.test and staff@example.test (password: #{DEVELOPMENT_PASSWORD})."
