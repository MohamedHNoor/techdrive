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

  describe "work queues" do
    def tiles = html.css("main ul[aria-label='Your work'] > li > a").map { [ it.text.squish, it["href"] ] }

    let(:now) { Time.zone.local(2026, 12, 18, 9, 0) }

    it "counts a lead manager's current leads at New and Qualified, pending proposals and their follow-ups due, each linking its list" do
      manager = world.staff_leads
      create_list(:lead, 2)
      create(:lead, stage: "qualified")
      contacted = create(:lead, stage: "contacted")
      [ :issued, :viewed, :accepted ].each { create(:proposal, it, lead: contacted) }
      create(:proposal, lead: contacted)
      [ now - 2.days, now.end_of_day - 1.minute, now.end_of_day + 1.minute ].each do |due_at|
        create(:follow_up, lead: contacted, assigned_to: manager, due_at:)
      end
      create(:follow_up, :done, lead: contacted, assigned_to: manager, due_at: now - 1.hour)
      create(:follow_up, lead: contacted, assigned_to: world.admin, due_at: now - 1.hour)
      archived = create(:lead, stage: "new")
      create(:follow_up, lead: archived, assigned_to: manager, due_at: now - 1.hour)
      archived.archive!(by: manager)
      sign_in_as(manager)

      travel_to(now) { get admin_root_path }

      expect(tiles).to eq([
        [ "New enquiries 2", admin_leads_path(stage: "new") ],
        [ "Qualified leads 1", admin_leads_path(stage: "qualified") ],
        [ "Pending proposals 2", admin_proposals_path ],
        [ "Follow-ups due 2", admin_follow_ups_path ]
      ])
      expect(html.css("main .dash-stat .dash-stat-count").map(&:text)).to eq(%w[ 2 1 2 2 ])
      expect(html.at("main .dash-stat.is-accent .dash-stat-label").text).to eq("New enquiries")
    end

    it "counts only the leads assigned to staff who can't manage leads, with no proposals tile" do
      sam = world.staff_sam
      create(:lead, assigned_to: sam)
      create(:lead, stage: "qualified", assigned_to: sam)
      create(:lead)
      create(:lead, stage: "qualified")
      create(:proposal, :issued)
      sign_in_as(sam)

      travel_to(now) { get admin_root_path }

      expect(tiles.map(&:first)).to eq([ "New enquiries 1", "Qualified leads 1", "Follow-ups due 0" ])
    end
  end

  describe "recent activity" do
    def entries = html.css("main ol[aria-label='Recent activity'] > li")

    it "lists the 10 newest entries on leads the person can open, archived ones included, each linking its lead" do
      sam = world.staff_sam
      mine = create(:lead, contact_name: "Aroha Ngata", assigned_to: sam)
      archived = create(:lead, contact_name: "Ben Old", assigned_to: sam)
      hidden = create(:lead, contact_name: "Hidden Lead")
      base = Time.zone.local(2026, 12, 18, 9, 0)
      10.times { create(:lead_activity, lead: mine, actor: sam, body: "Note #{it}", occurred_at: base + it.minutes) }
      create(:lead_activity, lead: archived, actor: world.admin, body: "Older note", occurred_at: base + 30.minutes)
      archived.update_columns(archived_at: base)
      create(:lead_activity, lead: hidden, body: "Someone else's note", occurred_at: base + 1.hour)
      sign_in_as(sam)

      get admin_root_path

      expect(html.at("main h2#recent-activity-title").text).to eq("Recent activity")
      expect(entries.size).to eq(10)
      expect(entries.first.text.squish).to eq("Ben Old Note Avery Admin 18 December 2026, 9:30 AM Older note")
      expect(entries.first.at("a")["href"]).to eq(admin_lead_path(archived))
      expect(entries.map { it.at("p").text }).to eq([ "Older note", *9.downto(1).map { "Note #{it}" } ])
      expect(entries.map { it.at("a").text }.uniq).to eq([ "Ben Old", "Aroha Ngata" ])
      expect(response.body).not_to include("Hidden Lead", "Someone else&#39;s note")
    end

    it "shows an empty state with no activity on the person's leads" do
      create(:lead_activity)
      sign_in_as(world.staff_sam)

      get admin_root_path

      expect(entries).to be_empty
      expect(html.at("main .dash-panel h3").text).to eq("No lead activity yet")
    end

    it "shows names and entries as text" do
      lead = create(:lead, contact_name: "<script>alert(1)</script>")
      create(:lead_activity, lead:, actor: create(:user, :staff, name: "<b>Bold</b> Staff"), body: "<i>note</i>")
      sign_in_as(world.admin)

      get admin_root_path

      expect(response.body).not_to include("<script>alert(1)</script>", "<b>Bold</b>", "<i>note</i>")
      expect(entries.first.text.squish).to start_with("<script>alert(1)</script> Note <b>Bold</b> Staff")
    end

    it "runs the same number of queries however many entries it shows" do
      count_queries = -> do
        queries = 0
        counter = ->(*, payload) { queries += 1 unless payload[:name].in?(%w[ SCHEMA TRANSACTION ]) || payload[:cached] }
        ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get admin_root_path }
        queries
      end
      sign_in_as(world.admin)
      create(:lead_activity)
      baseline = count_queries.call

      3.times { create(:lead_activity, actor: create(:user, :staff)) }

      expect(count_queries.call).to eq(baseline)
      expect(entries.size).to eq(4)
    end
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
