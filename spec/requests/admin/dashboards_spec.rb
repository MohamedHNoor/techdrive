require "rails_helper"

RSpec.describe "Admin dashboard", type: :request do
  it "redirects signed-out visitors to sign in" do
    get admin_root_path

    expect(response).to redirect_to(login_path)
  end

  it "shows staff their dashboard without the styleguide link" do
    sign_in_as(create(:user, :staff, name: "Sam Staff"))

    get admin_root_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Welcome, Sam Staff", "Sign out")
    expect(response.body).not_to include(admin_styleguide_path)
  end

  it "shows administrators the styleguide link outside production" do
    sign_in_as(create(:user, :admin))

    get admin_root_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include(admin_styleguide_path)
  end

  it "refuses client users with the 403 page" do
    sign_in_as(create(:user, :client))

    get admin_root_path

    expect(response).to have_http_status(:forbidden)
    expect(response.body).to include("You don't have access to this page.")
  end

  it "refuses staff whose membership is deactivated" do
    user = create(:user, :staff)
    sign_in_as(user)
    user.staff_membership.update!(deactivated_at: Time.current)

    get admin_root_path

    expect(response).to have_http_status(:forbidden)
  end

  it "escapes the user's name" do
    sign_in_as(create(:user, :staff, name: "<script>alert(1)</script>"))

    get admin_root_path

    expect(response.body).not_to include("<script>alert(1)</script>")
    expect(response.body).to include("&lt;script&gt;alert(1)&lt;/script&gt;")
  end
end
