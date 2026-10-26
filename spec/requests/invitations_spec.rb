require "rails_helper"

RSpec.describe "Invitations", type: :request do
  let(:user) { create(:user, :invited, name: "Riley <Staff>", email_address: "riley@example.test") }
  let(:token) { user.generate_token_for(:invitation) }
  let(:invalid_alert) { InvitationsController::INVALID_TOKEN_MESSAGE }

  def accept(password, confirmation = password, with: token)
    patch invitation_path(with), params: { user: { password: password, password_confirmation: confirmation } }
  end

  it "shows the password form for a valid token, escaping the name" do
    get invitation_path(token)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Welcome, Riley &lt;Staff&gt;", "riley@example.test", "Set password")
  end

  it "sets the password, then the invitee signs in with it" do
    accept("new-password-123")

    expect(response).to redirect_to(login_path)
    expect(flash[:notice]).to eq("Your account is ready. Please sign in.")
    expect(user.reload.invitation_accepted_at).to be_present

    post login_path, params: { email_address: "riley@example.test", password: "new-password-123" }

    expect(response).to redirect_to(root_url)
    expect(Session.where(user: user)).to exist
  end

  it "rejects a blank password" do
    accept("")

    expect(response).to have_http_status(:unprocessable_content)
    expect(user.reload.invitation_accepted_at).to be_nil
  end

  it "rejects a mismatched confirmation" do
    accept("new-password-123", "other-password-123")

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("doesn&#39;t match")
    expect(user.reload.invitation_accepted_at).to be_nil
  end

  it "returns 400 when the user parameters are missing" do
    patch invitation_path(token), params: { password: "new-password-123" }

    expect(response).to have_http_status(:bad_request)
  end

  shared_examples "an unusable link" do
    it "sends the visitor to sign in with an alert, for viewing and accepting" do
      get invitation_path(link)

      expect(response).to redirect_to(login_path)
      expect(flash[:alert]).to eq(invalid_alert)

      accept("new-password-123", with: link)

      expect(response).to redirect_to(login_path)
      expect(flash[:alert]).to eq(invalid_alert)
      expect(User.find(user.id).authenticate("new-password-123")).to be(false)
    end
  end

  context "after #{User::INVITATION_LIFETIME.inspect}" do
    let(:link) { token.tap { travel User::INVITATION_LIFETIME + 1.minute } }

    it_behaves_like "an unusable link"
  end

  context "once used" do
    let(:link) { token.tap { User.find(user.id).accept_invitation(password: "first-password-1", password_confirmation: "first-password-1") } }

    it_behaves_like "an unusable link"
  end

  context "after the invitation is sent again" do
    let(:link) { token.tap { travel(1.minute) { user.update!(invitation_sent_at: Time.current) } } }

    it_behaves_like "an unusable link"
  end

  context "for a deactivated user" do
    let(:link) { token.tap { user.update!(deactivated_at: Time.current) } }

    it_behaves_like "an unusable link"
  end

  context "with a made-up token" do
    let(:link) { "not-a-real-token" }

    it_behaves_like "an unusable link"
  end
end
