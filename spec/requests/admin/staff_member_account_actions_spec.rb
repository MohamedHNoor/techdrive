require "rails_helper"

RSpec.describe "Admin staff account actions", type: :request do
  include ActiveJob::TestHelper

  def html = Nokogiri::HTML(response.body)
  def buttons = html.css("form button, form input[type=submit]").map { it.text.strip.presence || it["value"] }

  let(:sam) { world.staff_sam }
  let(:membership) { sam.staff_membership }

  describe "non-admin staff" do
    it "are refused all three actions with 403" do
      pending_member = create(:user, :invited, :staff).staff_membership
      sign_in_as(world.staff_alex)

      post admin_staff_member_deactivation_path(membership)
      expect(response).to have_http_status(:forbidden)
      delete admin_staff_member_deactivation_path(membership)
      expect(response).to have_http_status(:forbidden)
      post admin_staff_member_invitation_path(pending_member)
      expect(response).to have_http_status(:forbidden)
      post admin_staff_member_deactivation_path(SecureRandom.uuid)
      expect(response).to have_http_status(:forbidden)

      expect(sam.reload).to be_active
    end
  end

  context "as an administrator" do
    before { sign_in_as(world.admin) }

    describe "deactivating" do
      it "signs the member out everywhere" do
        reset!
        sign_in_as(sam)
        expect(Session.where(user: sam)).to exist
        sam_cookie = cookies[:session_id]
        reset!
        sign_in_as(world.admin)

        post admin_staff_member_deactivation_path(membership)

        expect(response).to redirect_to(edit_admin_staff_member_path(membership))
        expect(flash[:notice]).to eq("Sam Staff is deactivated and signed out everywhere.")
        expect(sam.reload).to be_deactivated
        expect(Session.where(user: sam)).to be_empty

        reset!
        cookies[:session_id] = sam_cookie
        get admin_root_path
        expect(response).to redirect_to(login_path)
      end

      it "refuses the administrator's own account and changes nothing" do
        post admin_staff_member_deactivation_path(world.admin.staff_membership)

        expect(response).to have_http_status(:forbidden)
        expect(world.admin.reload).to be_active
      end

      it "shows Deactivate behind a confirmation, but not on the administrator's own page" do
        get edit_admin_staff_member_path(membership)
        expect(html.at_css("form[data-turbo-confirm] button").text).to eq("Deactivate")

        get edit_admin_staff_member_path(world.admin.staff_membership)
        expect(buttons).not_to include("Deactivate")
      end
    end

    describe "reactivating" do
      before { sam.update!(deactivated_at: Time.current) }

      it "lets the member sign in again" do
        get edit_admin_staff_member_path(membership)
        expect(buttons).to include("Reactivate")

        delete admin_staff_member_deactivation_path(membership)

        expect(response).to redirect_to(edit_admin_staff_member_path(membership))
        expect(sam.reload).to be_active

        reset!
        sign_in_as(sam)
        expect(response).to redirect_to(admin_root_url)
      end
    end

    describe "resending an invitation" do
      let(:pending_user) { create(:user, :invited, :staff, email_address: "riley@example.test") }
      let(:pending_member) { pending_user.staff_membership }

      it "sends a new link and makes the old one stop working" do
        old_token = pending_user.generate_token_for(:invitation)
        travel 1.minute

        expect { post admin_staff_member_invitation_path(pending_member) }
          .to have_enqueued_mail(InvitationMailer, :staff_invitation)

        expect(response).to redirect_to(edit_admin_staff_member_path(pending_member))
        expect(flash[:notice]).to eq("Invitation sent again to riley@example.test.")
        expect(User.find_by_token_for(:invitation, old_token)).to be_nil
        expect(User.find_by_token_for(:invitation, pending_user.reload.generate_token_for(:invitation))).to eq(pending_user)
        expect(AuditLog.last).to have_attributes(action: "user.invited", actor: world.admin, metadata: { "resent" => true })
      end

      it "refuses an accepted invitation" do
        post admin_staff_member_invitation_path(membership)

        expect(response).to have_http_status(:forbidden)
      end

      it "refuses a deactivated account" do
        pending_user.update!(deactivated_at: Time.current)

        expect { post admin_staff_member_invitation_path(pending_member) }.not_to have_enqueued_mail

        expect(response).to have_http_status(:forbidden)
      end

      it "offers Resend only while the invitation is pending" do
        get edit_admin_staff_member_path(pending_member)
        expect(buttons).to include("Resend invitation")

        get edit_admin_staff_member_path(membership)
        expect(buttons).not_to include("Resend invitation")
      end
    end
  end
end
