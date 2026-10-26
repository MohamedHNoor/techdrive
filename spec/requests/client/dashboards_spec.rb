require "rails_helper"

RSpec.describe "Portal dashboard", type: :request do
  it "redirects signed-out visitors to sign in" do
    get client_root_path

    expect(response).to redirect_to(login_path)
  end

  it "shows a client user their active organisations only" do
    user = create(:user, :client)
    user.organization_memberships.first.client_organization.update!(name: "Acme Ltd")
    create(:organization_membership, user: user, deactivated_at: Time.current,
      client_organization: create(:client_organization, name: "Former Client Ltd"))
    sign_in_as(user)

    get client_root_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Acme Ltd", "Sign out")
    expect(response.body).not_to include("Former Client Ltd")
  end

  it "escapes organisation names" do
    user = create(:user, :client)
    user.organization_memberships.first.client_organization.update!(name: "<script>alert(1)</script> Ltd")
    sign_in_as(user)

    get client_root_path

    expect(response.body).to include("&lt;script&gt;alert(1)&lt;/script&gt; Ltd")
    expect(response.body).not_to include("<script>alert(1)</script>")
  end

  it "checks the client's memberships once per request" do
    user = create(:user, :client)
    sign_in_as(user)
    queries = 0
    counter = ->(*, payload) { queries += 1 if payload[:sql].match?(/SELECT 1 AS one FROM "organization_memberships"/) }

    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get client_root_path }

    expect(queries).to eq(1)
  end

  it "answers 404 to staff" do
    sign_in_as(create(:user, :admin))

    get client_root_path

    expect(response).to have_http_status(:not_found)
  end

  it "answers 404 once the only membership is deactivated" do
    user = create(:user, :client)
    sign_in_as(user)
    user.organization_memberships.first.update!(deactivated_at: Time.current)

    get client_root_path

    expect(response).to have_http_status(:not_found)
  end
end
