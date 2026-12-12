require "rails_helper"

RSpec.describe "Admin dashboard", type: :request do
  it "redirects signed-out visitors to sign in" do
    get admin_root_path

    expect(response).to redirect_to(login_path)
  end

  def html = Nokogiri::HTML(response.body)

  it "greets staff by first name under today's date, with their role and a link to their account" do
    travel_to Time.zone.local(2026, 12, 5, 14, 30) do
      sign_in_as(create(:user, :staff, name: "Sam Staff"))

      get admin_root_path
    end

    expect(response).to have_http_status(:ok)
    expect(html.at("main time[datetime='2026-12-05']").text).to eq("Saturday 5 December")
    expect(html.at("main h1").text).to eq("Afternoon, Sam")
    expect(html.at("#app-sidebar a.sidebar-person")["href"]).to eq(account_path)
    expect(html.at("#app-sidebar .sidebar-person").text.squish).to eq("SS Sam Staff #{StaffMembership.last.role_label}")
    expect(response.body).to include("Sign out")
  end

  it "counts the active team, client organisations and client users, and pending invitations" do
    admin = create(:user, :admin)
    create(:user, :staff)
    create(:user, :staff, :deactivated)
    create(:user, :staff, :invited)
    client = create(:user, :client)
    create(:organization_membership, user: create(:user), client_organization: client.organization_memberships.first.client_organization)
    create(:user, :client).organization_memberships.first.update!(deactivated_at: Time.current)
    create(:client_organization, :archived)
    sign_in_as(admin)

    get admin_root_path

    stats = html.css("main dl.dash-stats > div").map { [ it.at("dt").text, it.at("dd").text ] }
    expect(stats).to eq([ [ "Team members", "3" ], [ "Client organisations", "2" ], [ "Client users", "2" ], [ "Invitations pending", "1" ] ])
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
    def sidebar_items = Nokogiri::HTML(response.body).css("#app-sidebar nav .sidebar-link").map { [ it.name, it.text.squish ] }
    def sidebar_links = sidebar_items.select { it.first == "a" }.map(&:last)

    it "lists the design's items: built screens as links, the rest dimmed and tagged Soon" do
      sign_in_as(world.admin)
      get admin_root_path

      expect(sidebar_items).to eq([ [ "a", "Dashboard" ], [ "span", "Delivery board Soon" ], [ "a", "Enquiries" ],
                                    [ "a", "Leads" ], [ "a", "Follow-ups" ], [ "a", "Proposals" ], [ "span", "Projects Soon" ], [ "a", "Clients" ],
                                    [ "span", "Time and reports Soon" ],
                                    [ "a", "Team" ], [ "a", "Email log" ], [ "a", "Settings" ] ])
      expect(Nokogiri::HTML(response.body).css("#app-sidebar nav span.is-soon").map { it["title"] })
        .to all(end_with("(coming soon)"))
    end

    it "offers no website content screens" do
      sign_in_as(world.admin)
      get admin_root_path

      expect(sidebar_links).not_to include("Pages", "Services", "FAQs", "Navigation", "Media")
      %w[ /admin/pages /admin/services /admin/faqs /admin/navigation_links /admin/media_assets ].each do |path|
        get path
        expect(response).to have_http_status(:not_found), path
      end
    end

    it "shows other staff only the screens they can open" do
      sign_in_as(world.staff_sam)
      get admin_root_path

      expect(sidebar_links).to eq([ "Dashboard", "Enquiries", "Leads", "Follow-ups" ])
    end

    it "links Proposals and Clients for staff who can manage leads, and keeps Clients dimmed for other staff" do
      sign_in_as(world.staff_leads)
      get admin_root_path
      expect(sidebar_links).to eq([ "Dashboard", "Enquiries", "Leads", "Follow-ups", "Proposals", "Clients" ])

      sign_in_as(world.staff_sam)
      get admin_root_path
      expect(sidebar_items).to include([ "span", "Clients Soon" ])
    end

    it "highlights the current section" do
      sign_in_as(world.admin)
      get admin_settings_path

      expect(Nokogiri::HTML(response.body).at("#app-sidebar nav a[aria-current=page]").text.squish).to eq("Settings")
    end
  end
end
