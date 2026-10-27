require "rails_helper"

RSpec.describe "Account sessions", type: :request do
  let(:user) { world.staff_sam }

  def html = Nokogiri::HTML(response.body)
  def rows = html.css("ul[aria-label=Sessions] > li")

  it "sends signed-out visitors to sign in" do
    get account_sessions_path

    expect(response).to redirect_to(login_path)
  end

  context "signed in" do
    before { sign_in_as(user) }

    let!(:current) { user.sessions.sole }

    it "lists the user's own unexpired sessions and marks this one" do
      create(:session, user: user, user_agent: "<script>alert(1)</script> Firefox", ip_address: "203.0.113.9")
      create(:session, user: user, last_active_at: 15.days.ago, user_agent: "Old browser")
      create(:session, user: world.staff_alex, user_agent: "Alex's browser")

      get account_sessions_path

      expect(response).to have_http_status(:ok)
      expect(rows.size).to eq(2)
      expect(rows.map(&:text).join).to include("This device", "203.0.113.9")
      expect(response.body).to include("&lt;script&gt;alert(1)&lt;/script&gt; Firefox")
      expect(response.body).not_to include("Old browser", "Alex's browser", "<script>alert(1)")
    end

    it "ends another session, which signs that browser out" do
      other_browser = open_session
      other_browser.post login_path, params: { email_address: user.email_address, password: "correct-horse-battery" }
      other = user.sessions.order(:created_at).last
      expect(other).not_to eq(current)

      delete account_session_path(other)

      expect(response).to redirect_to(account_sessions_path)
      expect(flash[:notice]).to eq("That session is ended.")
      expect(Session.exists?(other.id)).to be(false)
      expect(AuditLog.last).to have_attributes(action: "session.revoked", metadata: { "session_id" => other.id, "reason" => "ended_by_user" })

      other_browser.get admin_root_path
      # redirect_to checks this example's own response, so read the other browser's directly.
      expect(other_browser.response.location).to eq(login_url)
    end

    it "refuses to end the current session" do
      delete account_session_path(current)

      expect(response).to redirect_to(account_sessions_path)
      expect(flash[:alert]).to eq("Use Sign out to end this session.")
      expect(Session.exists?(current.id)).to be(true)
    end

    it "answers 404 for someone else's session and leaves it alone" do
      theirs = create(:session, user: world.staff_alex)

      delete account_session_path(theirs)

      expect(response).to have_http_status(:not_found)
      expect(Session.exists?(theirs.id)).to be(true)
    end

    it "runs the same number of queries however many sessions there are" do
      count_queries = lambda do
        queries = 0
        counter = ->(*, payload) { queries += 1 unless payload[:name].in?(%w[ SCHEMA TRANSACTION ]) || payload[:cached] }
        ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get account_sessions_path }
        queries
      end

      baseline = count_queries.call
      create_list(:session, 3, user: user)

      expect(count_queries.call).to eq(baseline)
    end
  end
end
