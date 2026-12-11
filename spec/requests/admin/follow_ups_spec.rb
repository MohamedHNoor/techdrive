require "rails_helper"

RSpec.describe "Admin my follow-ups", type: :request do
  def html = Nokogiri::HTML(response.body)
  def items = html.css("main ol[aria-label='My follow-ups'] > li")

  let!(:lead) { create(:lead, contact_name: "Jordan Lee", company_name: "Harbour & Co.") }

  before { lead.assign(world.staff_sam, by: world.admin) }

  it "lists the signed-in user's open follow-ups on current leads they can open, soonest first, overdue marked" do
    travel_to Time.zone.local(2026, 12, 15, 10, 0)
    later = create(:follow_up, lead: lead, assigned_to: world.staff_sam, due_at: Time.zone.local(2026, 12, 17, 9, 0), note: nil)
    create(:follow_up, lead: lead, assigned_to: world.staff_sam, due_at: Time.zone.local(2026, 12, 14, 9, 0), note: "<i>Quote</i>")
    create(:follow_up, :done, lead: lead, assigned_to: world.staff_sam)
    create(:follow_up, lead: lead, assigned_to: world.admin)
    archived = create(:lead).tap { it.assign(world.staff_sam, by: world.admin) }
    create(:follow_up, lead: archived, assigned_to: world.staff_sam)
    archived.archive!(by: world.admin)
    lost_access = create(:lead).tap { it.assign(world.staff_sam, by: world.admin) }
    create(:follow_up, lead: lost_access, assigned_to: world.staff_sam)
    lost_access.assign(world.staff_alex, by: world.admin)
    sign_in_as(world.staff_sam)

    get admin_follow_ups_path

    expect(response).to have_http_status(:ok)
    expect(html.at("main h1").text).to eq("My follow-ups")
    expect(html.at("#app-sidebar a[aria-current='page']").text.squish).to eq("Follow-ups")
    expect(items.map { it.text.squish }).to eq([
      "Jordan Lee · Harbour & Co. Due 14 December 2026, 9:00 AM Overdue <i>Quote</i> Mark done: Jordan Lee, <i>Quote</i>",
      "Jordan Lee · Harbour & Co. Due 17 December 2026, 9:00 AM Mark done: Jordan Lee, due 17 December 2026, 9:00 AM"
    ])
    expect(items.first.at("a")["href"]).to eq(admin_lead_path(lead, anchor: "follow-ups"))

    form = items.last.at("form")
    expect(form["action"]).to eq(admin_lead_follow_up_completion_path(lead, later))
    expect(form.at("input[name=return_to]")["value"]).to eq("my_follow_ups")
  end

  it "marks one done and comes back here" do
    follow_up = create(:follow_up, lead: lead, assigned_to: world.staff_sam)
    sign_in_as(world.staff_sam)

    post admin_lead_follow_up_completion_path(lead, follow_up), params: { return_to: "my_follow_ups" }

    expect(response).to redirect_to(admin_follow_ups_path)
    follow_redirect!
    expect(html.at("[role=status]").text.squish).to include("Follow-up marked done.")
    expect(items).to be_empty
  end

  it "shows an empty state when there is nothing open" do
    sign_in_as(world.staff_sam)

    get admin_follow_ups_path

    expect(html.at("main h2").text).to eq("No open follow-ups")
    expect(html.at("main").text.squish).to include("Follow-ups assigned to you appear here, soonest first.")
  end

  it "pages 25 at a time and sends a page past the end to the last page" do
    create_list(:follow_up, 26, lead: lead, assigned_to: world.staff_sam)
    sign_in_as(world.staff_sam)

    get admin_follow_ups_path
    expect(items.size).to eq(25)
    expect(html.at("nav[aria-label='Follow-up pages']").text.squish).to include("Page 1 of 2")

    get admin_follow_ups_path(page: 2)
    expect(items.size).to eq(1)

    get admin_follow_ups_path(page: 9)
    expect(response).to redirect_to(admin_follow_ups_path(page: 2))

    get admin_follow_ups_path(page: "0; DROP")
    expect(items.size).to eq(25)
  end

  it "loads each page's leads with one query" do
    3.times { create(:follow_up, lead: create(:lead).tap { it.assign(world.staff_sam, by: world.admin) }, assigned_to: world.staff_sam) }
    sign_in_as(world.staff_sam)

    queries = []
    callback = ->(*, payload) { queries << payload[:sql] if payload[:sql].match?(/FROM "leads"/) && payload[:name] != "SCHEMA" }
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { get admin_follow_ups_path }

    expect(items.size).to eq(3)
    expect(queries.count { it.start_with?("SELECT \"leads\".*") }).to eq(1)
  end

  it "refuses client users with 403" do
    sign_in_as(world.acme_owner)

    get admin_follow_ups_path

    expect(response).to have_http_status(:forbidden)
  end
end
