require "rails_helper"

RSpec.describe "Administrator sign-in codes", type: :request do
  let(:admin) { world.admin }
  let(:admin_session) { admin.sessions.sole }

  def sign_in_pending = sign_in_as(admin, mfa: false)
  def enter(code) = patch mfa_challenge_path, params: { code: code }
  def html = Nokogiri::HTML(response.body)
  def wrong_code = format("%06d", (last_mfa_code.to_i + 1) % 1_000_000)

  describe "signing in" do
    it "emails an administrator a code and sends them to the challenge" do
      expect { sign_in_pending }.to change { ActionMailer::Base.deliveries.size }.by(1)

      expect(response).to redirect_to(mfa_challenge_path)
      expect(admin_session).to be_mfa_pending
      expect(last_mfa_code).to match(/\A\d{6}\z/)
    end

    it "sends no code to staff or client users" do
      [ world.staff_sam, world.acme_owner ].each do |user|
        expect { sign_in_as(user, mfa: false) }.not_to change { ActionMailer::Base.deliveries.size }
        expect(response.location).not_to eq(mfa_challenge_url)
        delete logout_path
      end
    end
  end

  describe "the challenge" do
    before { sign_in_pending }

    it "shows the code form with the address it was sent to" do
      get mfa_challenge_path

      expect(response).to have_http_status(:ok)
      field = html.at_css("input#code")
      expect(field.to_h).to include("autocomplete" => "one-time-code", "inputmode" => "numeric", "maxlength" => "6")
      expect(response.body).to include("We emailed a 6-digit code to admin@example.test.", "Send a new code", "Sign out")
    end

    it "keeps the submitted code out of the request log" do
      enter("123456")

      expect(request.filtered_parameters["code"]).to eq("[FILTERED]")
    end

    it "lands in /admin with the right code" do
      enter(last_mfa_code)

      expect(response).to redirect_to(admin_root_url)
      expect(admin_session).not_to be_mfa_pending
      follow_redirect!
      expect(response).to have_http_status(:ok)
    end

    it "explains a wrong code and how many attempts are left" do
      enter(wrong_code)

      expect(response).to have_http_status(:unprocessable_content)
      expect(html.at_css("[role=alert]").text).to include("That code is incorrect. 4 attempts left.")
    end

    it "explains an expired code" do
      travel Session::MFA_CODE_LIFETIME + 1.second

      enter(last_mfa_code)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("That code has expired. Send a new code.")
    end

    it "locks after #{Session::MFA_MAX_ATTEMPTS} wrong codes" do
      code = last_mfa_code
      wrong = wrong_code
      Session::MFA_MAX_ATTEMPTS.times { enter(wrong) }

      enter(code)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Too many incorrect codes. Send a new code.")
      expect(admin_session).to be_mfa_pending
    end

    it "sends a verified or non-admin session on to its area" do
      enter(last_mfa_code)

      get mfa_challenge_path
      expect(response).to redirect_to(admin_root_url)
    end
  end

  describe "the gate" do
    before { sign_in_pending }

    it "keeps an unverified administrator on the challenge" do
      [ admin_root_path, admin_staff_members_path, admin_styleguide_path, client_root_path ].each do |path|
        get path
        expect(response).to redirect_to(mfa_challenge_path), "expected #{path} to redirect"
      end
    end

    it "still lets them sign out" do
      delete logout_path

      expect(response).to redirect_to(login_path)
      expect(admin.sessions).to be_empty
    end

    it "leaves public pages public" do
      get root_path

      expect(response).to have_http_status(:ok)
    end
  end

  it "returns to the page the administrator first asked for" do
    get admin_staff_members_path
    sign_in_pending
    enter(last_mfa_code)

    expect(response).to redirect_to("http://www.example.com/admin/staff")
  end

  describe "sending a new code" do
    before { sign_in_pending }

    it "refuses within a minute of the last code" do
      expect { post mfa_code_path }.not_to change { ActionMailer::Base.deliveries.size }

      expect(response).to redirect_to(mfa_challenge_path)
      expect(flash[:alert]).to eq("Wait a minute before asking for another code.")
    end

    it "replaces the code after a minute" do
      allow(SecureRandom).to receive(:random_number).with(1_000_000).and_return(222_222)
      first = last_mfa_code
      travel 1.minute + 1.second

      expect { post mfa_code_path }.to change { ActionMailer::Base.deliveries.size }.by(1)

      expect(flash[:notice]).to eq("We've sent a new code.")
      expect(last_mfa_code).to eq("222222")
      enter(first) unless first == "222222"
      expect(admin_session).to be_mfa_pending
      enter("222222")
      expect(response).to redirect_to(admin_root_url)
    end

    describe "hourly limit" do
      # The test cache is a null store; give the controller's store a real counter.
      let(:counter) { ActiveSupport::Cache::MemoryStore.new }

      before do
        allow(Mfa::CodesController.cache_store).to receive(:increment) { |*args, **options| counter.increment(*args, **options) }
      end

      it "refuses a sixth request in an hour" do
        5.times do
          travel 1.minute + 1.second
          post mfa_code_path
        end
        expect(flash[:notice]).to eq("We've sent a new code.")

        travel 1.minute + 1.second
        expect { post mfa_code_path }.not_to change { ActionMailer::Base.deliveries.size }

        expect(response).to redirect_to(mfa_challenge_path)
        expect(flash[:alert]).to eq("Too many codes requested. Try again later.")
      end
    end
  end
end
