require "rails_helper"
require "turbo/broadcastable/test_helper"

RSpec.describe "Admin notifications", type: :request do
  include Turbo::Broadcastable::TestHelper

  def html = Nokogiri::HTML(response.body)
  def list = html.at("main ol[aria-label='Notifications']")
  def items = list.css("> li")
  def texts = items.map { it.at("a").text.squish }
  def pages = html.at("main nav[aria-label='Notification pages']")

  let(:lead) { create(:lead, contact_name: "Priya Patel") }

  def notify(user, event: "enquiry.received", at: Time.current, **attributes)
    params = event == "lead.assigned" ? { "contact_name" => lead.contact_name, "actor_name" => "Avery Admin" }
                                      : { "contact_name" => lead.contact_name, "service_label" => "Business websites" }
    create(:notification, recipient: user, event: event, notifiable: lead, params: params, created_at: at, **attributes)
  end

  describe "the list" do
    it "shows the signed-in user's own notifications, newest first, with their icon, text, link and time" do
      sign_in_as(world.staff_leads)
      travel_to(Time.zone.local(2026, 12, 9, 9, 0)) { notify(world.staff_leads) }
      travel_to(Time.zone.local(2026, 12, 9, 10, 0)) { notify(world.staff_leads, event: "lead.assigned", read_at: Time.current) }
      notify(world.admin)
      notify(world.staff_sam, event: "lead.assigned")

      get admin_notifications_path

      expect(response).to have_http_status(:ok)
      expect(html.at("main h1").text).to eq("Notifications")
      expect(html.at("title").text).to eq("Notifications · TechDrive")
      expect(items.map { it.text.squish }).to eq([
        "Avery Admin assigned you Priya Patel 9 December 2026, 10:00 AM",
        "New enquiry from Priya Patel Business websites 9 December 2026, 9:00 AM Unread Mark as read: New enquiry from Priya Patel"
      ])
      expect(items.map { it.at("a")["href"] }).to all(eq(admin_lead_path(lead)))
      expect(items.first.at("time")["datetime"]).to eq("2026-12-09T10:00:00+13:00")
      expect(items.first.at("svg")).to be_present
      expect(items.first.css("form, .badge")).to be_empty
      expect(items.last.at(".badge").text).to eq("Unread")
      expect(items.last.at("a")["id"]).to eq("notification_#{Notification.find_by!(recipient: world.staff_leads, read_at: nil).id}")
      expect(items.last.at("a")["data-controller"]).to be_nil
      expect(pages).to be_nil
    end

    it "offers Mark as read for each unread item, and Mark all as read while any is unread" do
      sign_in_as(world.staff_sam)
      unread = notify(world.staff_sam, event: "lead.assigned")

      get admin_notifications_path

      button = items.first.at("form button")
      expect(items.first.at("form")["action"]).to eq(read_admin_notification_path(unread))
      expect(items.first.at("form input[name='_method']")["value"]).to eq("patch")
      expect(button.text.squish).to eq("Mark as read: Avery Admin assigned you Priya Patel")
      read_all = html.at("main form[action='#{read_all_admin_notifications_path}']")
      expect(read_all.at("button").text.squish).to eq("Mark all as read")
      expect(read_all.at("input[name='_method']")["value"]).to eq("patch")

      unread.update!(read_at: Time.current)
      get admin_notifications_path

      expect(html.css("main form")).to be_empty
    end

    it "keeps an item whose lead the user can no longer open, its link answering 404" do
      sign_in_as(world.staff_sam)
      notify(world.staff_sam, event: "lead.assigned")

      get admin_notifications_path
      expect(texts).to eq([ "Avery Admin assigned you Priya Patel" ])

      get items.first.at("a")["href"]
      expect(response).to have_http_status(:not_found)
    end

    it "shows the empty state with no notifications" do
      sign_in_as(world.admin)
      notify(world.staff_leads)

      get admin_notifications_path

      expect(list).to be_nil
      expect(html.at("main h2").text).to eq("No notifications yet")
      expect(html.at("main").text.squish).to include("Leads assigned to you, and new enquiries if you manage leads, appear here.")
      expect(html.css("main form")).to be_empty
    end

    it "shows HTML in the copied names as text" do
      sign_in_as(world.admin)
      create(:notification, recipient: world.admin, event: "enquiry.received", notifiable: lead,
                            params: { "contact_name" => "<script>alert(1)</script>", "service_label" => "<b>Bold</b>" })
      create(:notification, recipient: world.admin, event: "lead.assigned", notifiable: lead,
                            params: { "contact_name" => "<i>Lead</i>", "actor_name" => "<img src=x onerror=alert(1)>" })

      get admin_notifications_path

      expect(response.body).not_to include("<script>alert(1)</script>", "<b>Bold</b>", "<i>Lead</i>", "<img src=x")
      expect(html.css("main script, main b, main i, main img")).to be_empty
      expect(texts).to contain_exactly("New enquiry from <script>alert(1)</script>", "<img src=x onerror=alert(1)> assigned you <i>Lead</i>")
      expect(html.at("main").text).to include("<b>Bold</b>")
    end

    it "runs the same number of queries however many notifications it shows" do
      sign_in_as(world.admin)
      notify(world.admin)
      count_queries = lambda do
        queries = 0
        counter = ->(*, payload) { queries += 1 unless payload[:name].in?(%w[ SCHEMA TRANSACTION ]) || payload[:cached] }
        ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get admin_notifications_path }
        queries
      end

      baseline = count_queries.call
      notify(world.admin, event: "lead.assigned")
      notify(world.admin, notifiable: create(:lead), read_at: Time.current)

      expect(count_queries.call).to eq(baseline)
      expect(items.size).to eq(3)
    end

    context "with more than one page" do
      before do
        sign_in_as(world.admin)
        26.times { |n| notify(world.admin, at: (26 - n).minutes.ago, params: { "contact_name" => format("Lead %02d", n + 1) }) }
      end

      it "shows 25 a page, with Previous and Next links" do
        get admin_notifications_path

        expect(items.size).to eq(25)
        expect(texts.first).to eq("New enquiry from Lead 26")
        expect(pages.text.squish).to eq("Previous Page 1 of 2 Next")

        get pages.at("a:contains('Next')")["href"]

        expect(request.query_parameters).to eq("page" => "2")
        expect(texts).to eq([ "New enquiry from Lead 01" ])
      end

      it "redirects a page past the end to the last page, and treats a malformed page as page 1" do
        get admin_notifications_path(page: "999")
        expect(response).to redirect_to(admin_notifications_path(page: 2))

        [ "0", "-1", "abc", "9999999" ].each do |page|
          get admin_notifications_path(page: page)
          expect(texts.first).to eq("New enquiry from Lead 26"), page
        end
      end

      it "keeps the page on Mark as read" do
        get admin_notifications_path(page: 2)

        expect(items.first.at("form")["action"]).to eq(read_admin_notification_path(Notification.newest_first.last, page: 2))
      end
    end
  end

  describe "marking one as read" do
    before { sign_in_as(world.staff_leads) }

    let!(:notification) { notify(world.staff_leads) }

    it "marks it read once, returning to the same page with its link in focus and no message" do
      freeze_time do
        patch read_admin_notification_path(notification, page: 2)

        expect(response).to redirect_to(admin_notifications_path(page: 2))
        expect(flash[:notice]).to be_nil
        expect(flash[:alert]).to be_nil
        expect(flash[:scroll_to]).to eq("notification_#{notification.id}")
        expect(notification.reload.read_at).to eq(Time.current)
      end

      travel 1.hour
      expect { patch read_admin_notification_path(notification) }.not_to change { notification.reload.read_at }
      expect(response).to redirect_to(admin_notifications_path)

      get admin_notifications_path
      expect(items.first.at("a")["data-controller"]).to eq("scroll-into-view")
      expect(items.first.css("form, .badge")).to be_empty
    end

    it "keeps the page only when it is a positive whole number" do
      [ "0", "-1", "abc", "1.5", "9999999" ].each do |page|
        patch read_admin_notification_path(notification, page: page)
        expect(response).to redirect_to(admin_notifications_path), page
      end

      patch "#{read_admin_notification_path(notification)}?page[]=2"
      expect(response).to redirect_to(admin_notifications_path)
    end

    it "answers 404 for someone else's notification, changing nothing" do
      others = notify(world.admin)

      patch read_admin_notification_path(others)

      expect(response).to have_http_status(:not_found)
      expect(others.reload.read_at).to be_nil

      patch read_admin_notification_path(SecureRandom.uuid)
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "marking all as read" do
    it "marks only the user's unread notifications read, with a notice" do
      sign_in_as(world.staff_leads)
      read_yesterday = 1.day.ago.change(usec: 0)
      earlier = notify(world.staff_leads, read_at: read_yesterday)
      unread = [ notify(world.staff_leads), notify(world.staff_leads, event: "lead.assigned") ]
      others = notify(world.admin)

      freeze_time do
        patch read_all_admin_notifications_path

        expect(response).to redirect_to(admin_notifications_path)
        expect(flash[:notice]).to eq("Marked all notifications as read.")
        expect(unread.map { it.reload.read_at }).to all(eq(Time.current))
        expect(earlier.reload.read_at).to eq(read_yesterday)
        expect(others.reload.read_at).to be_nil
      end
    end
  end

  describe "the bell" do
    def bell = html.at("header a#notification_bell")
    def stream_sources = html.css("turbo-cable-stream-source")

    def unread(user, count)
      Notification.insert_all(Array.new(count) do
        { recipient_id: user.id, event: "enquiry.received", notifiable_type: "Lead", notifiable_id: lead.id, params: {} }
      end)
    end

    it "sits in the admin top bar before Sign out, linking to the notifications" do
      sign_in_as(world.staff_sam)

      get admin_root_path

      expect(bell["href"]).to eq(admin_notifications_path)
      expect(bell["aria-label"]).to eq("Notifications")
      expect(bell.at("svg[aria-hidden='true']")).to be_present
      expect(bell.at(".badge")).to be_nil
      header_controls = html.css("header a#notification_bell, header form[action='/logout'] button").map { it["id"] || it.text }
      expect(header_controls).to eq([ "notification_bell", "Sign out" ])
    end

    it "shows the unread count, and 99+ above 99, naming the full count" do
      sign_in_as(world.staff_leads)
      unread(world.staff_leads, 3)
      notify(world.staff_leads, read_at: Time.current)
      unread(world.admin, 5)

      get admin_leads_path
      expect(bell["aria-label"]).to eq("Notifications, 3 unread")
      expect(bell.at(".badge").text).to eq("3")
      expect(bell.at(".badge")["aria-hidden"]).to eq("true")

      unread(world.staff_leads, 97)
      get admin_leads_path
      expect(bell["aria-label"]).to eq("Notifications, 100 unread")
      expect(bell.at(".badge").text).to eq("99+")
    end

    it "subscribes the page to the signed-in user's own signed stream, and no one else's" do
      sign_in_as(world.staff_sam)

      get admin_notifications_path

      expect(stream_sources.size).to eq(1)
      expect(stream_sources.first["channel"]).to eq("Turbo::StreamsChannel")
      signed = stream_sources.first["signed-stream-name"]
      expect(Turbo::StreamsChannel.verified_stream_name(signed)).to eq("#{world.staff_sam.to_gid_param}:notifications")
      expect(signed).not_to include(world.staff_sam.to_gid_param)
    end

    it "is not in the client portal" do
      sign_in_as(world.acme_owner)

      get client_root_path

      expect(response).to have_http_status(:ok)
      expect(html.at("#notification_bell")).to be_nil
      expect(stream_sources).to be_empty
    end

    it "updates live when one is marked read, or all are" do
      sign_in_as(world.staff_leads)
      first, second = notify(world.staff_leads), notify(world.staff_leads)
      notify(world.staff_leads)

      bells = capture_turbo_stream_broadcasts([ world.staff_leads, :notifications ]) { patch read_admin_notification_path(first) }
      expect(bells.map { [ it["action"], it["target"] ] }).to eq([ %w[ replace notification_bell ] ])
      expect(bells.first.at("template a#notification_bell")["aria-label"]).to eq("Notifications, 2 unread")

      expect(capture_turbo_stream_broadcasts([ world.staff_leads, :notifications ]) { patch read_admin_notification_path(first) }).to be_empty

      bells = capture_turbo_stream_broadcasts([ world.staff_leads, :notifications ]) { patch read_all_admin_notifications_path }
      expect(bells.size).to eq(1)
      expect(bells.first.at("template a#notification_bell")["aria-label"]).to eq("Notifications")
      expect(bells.first.at("template .badge")).to be_nil
      expect(second.reload.read_at).to be_present
    end
  end

  describe "refusals" do
    it "refuses client users with 403" do
      sign_in_as(world.acme_owner)
      notification = notify(world.admin)

      get admin_notifications_path
      expect(response).to have_http_status(:forbidden)

      patch read_admin_notification_path(notification)
      expect(response).to have_http_status(:forbidden)

      patch read_all_admin_notifications_path
      expect(response).to have_http_status(:forbidden)
      expect(notification.reload.read_at).to be_nil
    end

    it "redirects signed-out visitors to sign in" do
      notification = notify(world.admin)

      get admin_notifications_path
      expect(response).to redirect_to(login_path)

      patch read_admin_notification_path(notification)
      expect(response).to redirect_to(login_path)

      patch read_all_admin_notifications_path
      expect(response).to redirect_to(login_path)
      expect(notification.reload.read_at).to be_nil
    end
  end
end
