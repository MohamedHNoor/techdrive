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

  describe "sidebar entries" do
    def sidebar_links = Nokogiri::HTML(response.body).css("#app-sidebar nav a").map { it.text.squish }

    it "shows the administrator Media and Settings" do
      sign_in_as(world.admin)
      get admin_root_path

      expect(sidebar_links).to include("Media", "Settings")
    end

    it "shows staff with the content permission Media only" do
      sign_in_as(world.staff_content)
      get admin_root_path

      expect(sidebar_links).to include("Media")
      expect(sidebar_links).not_to include("Settings")
    end

    it "shows other staff neither" do
      sign_in_as(world.staff_sam)
      get admin_root_path

      expect(sidebar_links).not_to include("Media", "Settings")
    end

    it "highlights the current section" do
      sign_in_as(world.admin)
      get admin_settings_path

      expect(Nokogiri::HTML(response.body).at("#app-sidebar nav a[aria-current=page]").text.squish).to eq("Settings")
    end
  end
end
