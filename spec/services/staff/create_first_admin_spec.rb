require "rails_helper"

RSpec.describe Staff::CreateFirstAdmin do
  let(:attributes) { { name: "Avery Admin", email_address: "Avery@Example.test", password: "first-admin-password" } }

  it "creates an accepted administrator and records it as a system action" do
    freeze_time

    result = described_class.call(**attributes)

    expect(result).to be_success
    user = result.record
    expect(user).to be_persisted.and(be_admin)
    expect(user).to have_attributes(email_address: "avery@example.test", invitation_accepted_at: Time.current)
    expect(AuditLog.last).to have_attributes(action: "staff.created", actor: nil, actor_label: "system",
      auditable: user, metadata: { "role" => "admin" })
  end

  it "takes the advisory lock before checking for an administrator" do
    statements = []
    callback = ->(*, payload) { statements << payload[:sql] }

    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { described_class.call(**attributes) }

    lock_index = statements.index { it.include?("pg_advisory_xact_lock(#{described_class::LOCK_KEY})") }
    check_index = statements.index { it.include?(%(FROM "staff_memberships")) }
    expect(lock_index).to be < check_index
  end

  it "refuses when an active administrator already exists" do
    create(:user, :admin)

    result = nil
    expect { result = described_class.call(**attributes) }.not_to change(User, :count)

    expect(result).not_to be_success
    expect(result.errors).to eq([ "An administrator already exists." ])
  end

  it "allows a new administrator when the only one is deactivated" do
    create(:user, :admin, :deactivated)

    expect(described_class.call(**attributes)).to be_success
  end

  it "returns validation errors without saving anything" do
    result = described_class.call(**attributes, password: "short", password_confirmation: "short")

    expect(result).not_to be_success
    expect(result.errors).to include(a_string_matching(/Password is too short/))
    expect(User.count).to eq(0)
    expect(AuditLog.count).to eq(0)
  end

  it "rejects a mismatched confirmation" do
    result = described_class.call(**attributes, password_confirmation: "something-else")

    expect(result.errors).to include("Password confirmation doesn't match Password")
  end
end
