require "rails_helper"

RSpec.describe "Account", type: :request do
  def html = Nokogiri::HTML(response.body)

  it "sends signed-out visitors to sign in" do
    get account_path
    expect(response).to redirect_to(login_path)

    patch account_path, params: { user: { name: "X" } }
    expect(response).to redirect_to(login_path)
  end

  {
    "an administrator" => [ :admin, "Admin" ],
    "a staff user" => [ :staff_sam, "Admin" ],
    "a client user" => [ :acme_owner, "Client portal" ]
  }.each do |who, (person, area)|
    it "shows #{who} their account in the #{area} frame" do
      sign_in_as(world.public_send(person))

      get account_path

      expect(response).to have_http_status(:ok)
      expect(html.at_css("header").text).to include("Account")
      expect(html.css("nav[aria-label]").map { it["aria-label"] })
        .to include(a_string_starting_with("#{area == "Admin" ? "Admin" : "Portal"} navigation"))
      expect(response.body).to include(world.public_send(person).email_address)
    end
  end

  it "uses the auth card for a user with no area" do
    user = create(:user)
    sign_in_as(user)

    get account_path

    expect(response).to have_http_status(:ok)
    expect(html.at_css("main.card")).to be_present
  end

  it "links the name at the sidebar's foot to the account" do
    sign_in_as(world.staff_sam)
    get admin_root_path

    expect(html.at_css("aside a.sidebar-person[href='/account'] .sidebar-person-name").text).to eq("Sam Staff")
  end

  describe "profile" do
    let(:user) { world.staff_sam }

    before { sign_in_as(user) }

    it "saves the name and time zone" do
      patch account_path, params: { user: { name: "Samuel Staff", time_zone: "America/New_York" } }

      expect(response).to redirect_to(account_path)
      expect(flash[:notice]).to eq("Your profile is saved.")
      expect(user.reload).to have_attributes(name: "Samuel Staff", time_zone: "America/New_York")
    end

    it "offers one option per IANA zone, with the user's selected" do
      get account_path

      values = html.css("select#user_time_zone option").map { it["value"] }
      expect(values).to include("Pacific/Auckland", "America/New_York")
      expect(values).to eq(values.uniq)
      expect(html.at_css("select#user_time_zone option[selected]")["value"]).to eq("Pacific/Auckland")
    end

    it "refuses a blank name or unknown time zone" do
      patch account_path, params: { user: { name: "", time_zone: "Mars/Olympus" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(html.css("#user_name_error").text).to include("can't be blank")
      expect(html.css("#user_time_zone_error").text).to be_present
      expect(user.reload.name).to eq("Sam Staff")
    end

    it "ignores an email address change" do
      patch account_path, params: { user: { name: "Sam Staff", email_address: "evil@example.test" } }

      expect(user.reload.email_address).to eq("sam@example.test")
    end
  end

  describe "password" do
    let(:user) { world.staff_sam }

    def change(current, new_password, confirmation = new_password)
      patch account_password_path, params: { user: { current_password: current, password: new_password, password_confirmation: confirmation } }
    end

    before { sign_in_as(user) }

    it "changes the password, keeps this session and ends the others" do
      other = create(:session, user: user)

      change("correct-horse-battery", "brand-new-password")

      expect(response).to redirect_to(account_path)
      expect(flash[:notice]).to eq("Your password is changed. Other sessions are signed out.")
      expect(user.reload.authenticate("brand-new-password")).to be_truthy
      expect(Session.exists?(other.id)).to be(false)
      expect(user.sessions.count).to eq(1)
      get account_path
      expect(response).to have_http_status(:ok)
    end

    it "refuses a wrong current password and changes nothing" do
      change("wrong-password", "brand-new-password")

      expect(response).to have_http_status(:unprocessable_content)
      expect(html.css("#password-form #user_current_password_error").text).to include("is incorrect")
      expect(user.reload.authenticate("correct-horse-battery")).to be_truthy
    end

    it "refuses a blank, short or mismatched new password" do
      [ [ "", "" ], [ "short", "short" ], [ "brand-new-password", "different-password" ] ].each do |password, confirmation|
        change("correct-horse-battery", password, confirmation)

        expect(response).to have_http_status(:unprocessable_content)
        expect(html.css("#password-form [role=alert]")).to be_present
      end
      expect(user.reload.authenticate("correct-horse-battery")).to be_truthy
    end

    it "keeps the profile form free of password errors" do
      change("wrong-password", "brand-new-password")

      expect(html.at_css("form[action='/account'] [role=alert]")).to be_nil
      expect(html.at_css("input#user_name")["value"]).to eq("Sam Staff")
    end

    describe "rate limit" do
      let(:counter) { ActiveSupport::Cache::MemoryStore.new }

      before do
        allow(Account::PasswordsController.cache_store).to receive(:increment) { |*args, **options| counter.increment(*args, **options) }
      end

      it "refuses the eleventh attempt within three minutes" do
        10.times { change("wrong-password", "brand-new-password") }
        expect(response).to have_http_status(:unprocessable_content)

        change("correct-horse-battery", "brand-new-password")

        expect(response).to redirect_to(account_path)
        expect(flash[:alert]).to eq("Try again later.")
        expect(user.reload.authenticate("correct-horse-battery")).to be_truthy
      end
    end
  end
end
