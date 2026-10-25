require "rails_helper"

RSpec.describe "Sessions", type: :request do
  let(:user) { create(:user) }

  describe "GET /login" do
    it "renders the sign-in form without a sign-up link" do
      get "/login"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(%(action="/login"))
      expect(response.body).to include("Sign in", "Forgot password?")
      expect(response.body).not_to match(/sign up/i)
    end
  end

  describe "POST /login" do
    it "signs in, records the session and redirects home" do
      freeze_time

      expect { sign_in_as(user) }.to change(Session, :count).by(1)

      expect(response).to redirect_to(root_url)
      session = user.sessions.last
      expect(session.last_active_at).to eq(Time.current)
      expect(user.reload.last_sign_in_at).to eq(Time.current)
      expect(AuditLog.last).to have_attributes(action: "session.created", actor: user, auditable: user, actor_label: "user",
        metadata: { "session_id" => session.id })
      expect(AuditLog.last.ip_address.to_s).to eq("127.0.0.1")
    end

    shared_examples "a generic failure" do
      it "re-renders the form with one generic message and records the attempt" do
        expect { post login_path, params: { email_address: email, password: password } }
          .not_to change(Session, :count)

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include(SessionsController::FAILURE_MESSAGE)
        expect(response.body).to include(%(value="#{email}"))
        expect(response.body).not_to include(password)

        log = AuditLog.last
        expect(log).to have_attributes(action: "session.failed", actor: nil, actor_label: "user",
          metadata: { "reason" => "invalid_credentials" })
        expect(log.auditable).to eq(expected_auditable)
        expect(log.metadata.to_s).not_to include(email)
      end
    end

    context "with a wrong password" do
      let(:email) { user.email_address }
      let(:password) { "wrong-password-123" }
      let(:expected_auditable) { user }

      it_behaves_like "a generic failure"
    end

    context "with an unknown email address" do
      let(:email) { "nobody@example.test" }
      let(:password) { "whatever-password" }
      let(:expected_auditable) { nil }

      it_behaves_like "a generic failure"
    end

    context "with a deactivated user and the right password" do
      let(:deactivated) { create(:user, :deactivated) }
      let(:email) { deactivated.email_address }
      let(:password) { "correct-horse-battery" }
      let(:expected_auditable) { deactivated }

      it_behaves_like "a generic failure"
    end

    it "treats a missing password as a generic failure" do
      post login_path, params: { email_address: user.email_address }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(SessionsController::FAILURE_MESSAGE)
      expect(AuditLog.last).to have_attributes(action: "session.failed", auditable: user)
    end

    it "treats a missing email address as a generic failure" do
      post login_path, params: { password: "correct-horse-battery" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(AuditLog.last).to have_attributes(action: "session.failed", auditable: nil)
    end

    it "treats a non-scalar email address as a generic failure" do
      post login_path, params: { email_address: { "$ne" => "" }, password: "correct-horse-battery" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(SessionsController::FAILURE_MESSAGE)
      expect(user.sessions).to be_empty
    end

    describe "rate limit" do
      # The test cache is a null store, so give the store SessionsController
      # captured at load time a real counter for this example.
      let(:counter) { ActiveSupport::Cache::MemoryStore.new }

      before do
        allow(SessionsController.cache_store).to receive(:increment) { |*args, **options| counter.increment(*args, **options) }
      end

      it "refuses the eleventh attempt within three minutes" do
        10.times { post login_path, params: { email_address: "nobody@example.test", password: "nope-nope" } }
        expect(response).to have_http_status(:unprocessable_content)

        sign_in_as(user)

        expect(response).to redirect_to(login_path)
        expect(flash[:alert]).to eq("Try again later.")
        expect(user.sessions).to be_empty
      end
    end
  end

  describe "an existing session" do
    before { sign_in_as(user) }

    let!(:session) { user.sessions.last }

    it "lets the user sign out and records it" do
      delete logout_path

      expect(response).to redirect_to(login_path)
      expect(flash[:notice]).to eq("You have signed out.")
      expect(Session.exists?(session.id)).to be(false)
      expect(AuditLog.last).to have_attributes(action: "session.revoked", metadata: { "session_id" => session.id, "reason" => "signed_out" })
    end

    it "refreshes last_active_at on requests at most once a minute" do
      signed_in_at = session.last_active_at

      travel 30.seconds
      get root_path
      expect(session.reload.last_active_at).to eq(signed_in_at)

      travel 31.seconds
      get root_path
      expect(session.reload.last_active_at).to be_within(1.second).of(Time.current)
    end

    it "stays alive while the user keeps using it" do
      travel 13.days
      get root_path

      travel 2.days
      get root_path

      expect(response).to have_http_status(:ok)
      expect(Session.exists?(session.id)).to be(true)
      expect(response.body).to include("Sign out")
    end

    it "is ended after 14 days of inactivity" do
      travel 14.days + 1.second

      delete logout_path

      expect(response).to redirect_to(login_path)
      expect(flash[:alert]).to eq(Authentication::SESSION_ENDED_MESSAGE)
      expect(Session.exists?(session.id)).to be(false)
      expect(AuditLog.last).to have_attributes(action: "session.revoked", metadata: { "session_id" => session.id, "reason" => "expired" })
    end

    it "returns home after signing in again when the expired request was not a GET" do
      travel 14.days + 1.second
      delete logout_path
      expect(response).to redirect_to(login_path)

      sign_in_as(user)

      expect(response).to redirect_to(root_url)
    end

    it "is ended when the user is deactivated" do
      user.update_column(:deactivated_at, Time.current)

      delete logout_path

      expect(response).to redirect_to(login_path)
      expect(flash[:alert]).to eq(Authentication::SESSION_ENDED_MESSAGE)
      expect(AuditLog.last).to have_attributes(action: "session.revoked", metadata: { "session_id" => session.id, "reason" => "deactivated" })
    end
  end

  describe "an administrator session" do
    let(:user) { create(:user, :admin) }

    before { sign_in_as(user) }

    it "is ended after 12 hours of inactivity" do
      travel 12.hours + 1.second

      delete logout_path

      expect(flash[:alert]).to eq(Authentication::SESSION_ENDED_MESSAGE)
      expect(user.sessions).to be_empty
    end
  end

  it "ends a session 30 days after sign-in even when it stays active" do
    sign_in_as(user)
    session = user.sessions.last
    travel 30.days + 1.second
    session.update_column(:last_active_at, Time.current)

    delete logout_path

    expect(flash[:alert]).to eq(Authentication::SESSION_ENDED_MESSAGE)
    expect(Session.exists?(session.id)).to be(false)
  end
end
