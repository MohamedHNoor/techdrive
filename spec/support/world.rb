# The shared test world (docs/testing-strategy.md §3): clearly fictional people
# and organisations on example.test. Each record is created the first time an
# example asks for it, so specs pay only for what they use. Projects join the
# world when they exist (feature 24): staff_alex will be on acme_website.
class SpecWorld
  include FactoryBot::Syntax::Methods

  CLIENT_ROLES = {
    owner: { role: "owner" },
    collaborator: { role: "collaborator" },
    billing_contact: { role: "collaborator", billing_contact: true },
    approver: { role: "collaborator", approver: true }
  }.freeze

  def admin = @admin ||= staff_user("Avery Admin", "admin", role: "admin")
  def staff_alex = @staff_alex ||= staff_user("Alex Staff", "alex")
  def staff_sam = @staff_sam ||= staff_user("Sam Staff", "sam")
  def staff_finance = @staff_finance ||= staff_user("Fin Staff", "finance", can_view_finance: true, can_manage_finance: true)
  def staff_content = @staff_content ||= staff_user("Cleo Content", "content", can_manage_content: true)
  def staff_leads = @staff_leads ||= staff_user("Lee Leads", "leads", can_manage_leads: true)

  def acme = @acme ||= create(:client_organization, name: "Acme Ltd", country: "NZ")
  def globex = @globex ||= create(:client_organization, name: "Globex Inc", country: "US")

  %i[ acme globex ].each do |organization|
    CLIENT_ROLES.each do |name, attributes|
      define_method(:"#{organization}_#{name}") do
        instance_variable_get(:"@#{organization}_#{name}") ||
          instance_variable_set(:"@#{organization}_#{name}", client_user(organization, name, attributes))
      end
    end
  end

  def staff = [ admin, staff_alex, staff_sam, staff_finance ]
  def clients = %i[ acme globex ].flat_map { |organization| CLIENT_ROLES.keys.map { public_send(:"#{organization}_#{it}") } }

  private
    def staff_user(name, handle, role: "staff", **flags)
      create(:user, name: name, email_address: "#{handle}@example.test").tap do |user|
        create(:staff_membership, user: user, role: role, **flags)
      end
    end

    def client_user(organization, name, attributes)
      create(:user, name: "#{organization.capitalize} #{name.to_s.humanize}", email_address: "#{name}@#{organization}.example.test").tap do |user|
        create(:organization_membership, user: user, client_organization: public_send(organization), **attributes)
      end
    end
end

module WorldHelper
  def world = @world ||= SpecWorld.new
end

RSpec.configure do |config|
  config.include WorldHelper
end
