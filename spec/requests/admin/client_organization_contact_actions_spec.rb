require "rails_helper"

RSpec.describe "Admin client organisation contact actions", type: :request do
  def html = Nokogiri::HTML(response.body)
  def access_buttons = html.css("main form[action] button").map { it.text.squish } - [ "Save changes" ]

  let(:organization) { world.acme }
  let(:accepted) { world.acme_collaborator.organization_memberships.sole }
  let(:pending) do
    user = create(:user, :invited, name: "Pat Pending", email_address: "pat@example.test", invitation_sent_at: 2.days.ago)
    create(:organization_membership, user: user, client_organization: organization)
  end

  [ :admin, :staff_leads ].each do |person|
    context "as #{person}" do
      let(:manager) { world.public_send(person) }

      before { sign_in_as(manager) }

      describe "resending an invitation" do
        it "offers Resend only while the invitation is pending" do
          get edit_admin_client_organization_contact_path(organization, pending)
          expect(access_buttons).to eq([ "Resend invitation", "Deactivate" ])

          get edit_admin_client_organization_contact_path(organization, accepted)
          expect(access_buttons).to eq([ "Deactivate" ])
        end

        it "sends a new link that replaces the old one, and records it" do
          old_token = pending.user.generate_token_for(:invitation)

          expect { post admin_client_organization_contact_invitation_path(organization, pending) }
            .to have_enqueued_mail(InvitationMailer, :client_invitation).with(pending, invited_by: manager)

          expect(response).to redirect_to(edit_admin_client_organization_contact_path(organization, pending))
          expect(flash[:notice]).to eq("Invitation sent again to pat@example.test.")
          user = pending.user.reload
          expect(user.invitation_sent_at).to be_within(1.minute).of(Time.current)
          expect(User.find_by_token_for(:invitation, old_token)).to be_nil
          expect(User.find_by_token_for(:invitation, user.generate_token_for(:invitation))).to eq(user)
          expect(AuditLog.where(action: "user.invited").sole).to have_attributes(actor: manager, auditable: user,
            client_organization: organization,
            metadata: { "organization_membership_id" => pending.id, "role" => "collaborator", "resent" => true })
        end

        it "refuses a contact who has accepted, or who is deactivated, with 403" do
          post admin_client_organization_contact_invitation_path(organization, accepted)
          expect(response).to have_http_status(:forbidden)

          pending.update!(deactivated_at: Time.current)
          expect { post admin_client_organization_contact_invitation_path(organization, pending) }
            .not_to(change { pending.user.reload.invitation_sent_at })
          expect(response).to have_http_status(:forbidden)
        end
      end

      describe "deactivating and reactivating" do
        it "deactivates a contact, records it and offers Reactivate" do
          post admin_client_organization_contact_deactivation_path(organization, accepted)

          expect(response).to redirect_to(edit_admin_client_organization_contact_path(organization, accepted))
          expect(flash[:notice]).to eq("Acme Collaborator is deactivated and can no longer see Acme Ltd in the portal.")
          expect(accepted.reload).not_to be_active
          expect(world.acme_collaborator.reload).to be_active
          expect(AuditLog.where(action: "organization_membership.changed").sole).to have_attributes(actor: manager,
            auditable: accepted, client_organization: organization, metadata: { "change" => "deactivated" })

          follow_redirect!
          expect(html.at("main").text).to include("Deactivated")
          expect(access_buttons).to eq([ "Reactivate" ])
        end

        it "refuses to deactivate twice" do
          accepted.update!(deactivated_at: 1.day.ago)

          expect { post admin_client_organization_contact_deactivation_path(organization, accepted) }
            .not_to(change { accepted.reload.deactivated_at })
          expect(response).to have_http_status(:forbidden)
        end

        it "reactivates a deactivated contact and records it" do
          accepted.update!(deactivated_at: 1.day.ago)

          delete admin_client_organization_contact_deactivation_path(organization, accepted)

          expect(response).to redirect_to(edit_admin_client_organization_contact_path(organization, accepted))
          expect(flash[:notice]).to eq("Acme Collaborator is reactivated and can see Acme Ltd in the portal again.")
          expect(accepted.reload).to be_active
          expect(AuditLog.where(action: "organization_membership.changed").sole.metadata).to eq("change" => "reactivated")
        end

        it "refuses to reactivate an active contact" do
          delete admin_client_organization_contact_deactivation_path(organization, accepted)

          expect(response).to have_http_status(:forbidden)
        end
      end

      it "answers 404 for another organisation's contact" do
        others = world.globex_collaborator.organization_memberships.sole

        post admin_client_organization_contact_deactivation_path(organization, others)
        expect(response).to have_http_status(:not_found)

        post admin_client_organization_contact_invitation_path(organization, others)
        expect(response).to have_http_status(:not_found)
        expect(others.reload).to be_active
      end
    end
  end

  it "refuses staff who cannot manage leads with 403 before any lookup" do
    sign_in_as(world.staff_sam)

    post admin_client_organization_contact_invitation_path(organization, pending)
    expect(response).to have_http_status(:forbidden)

    post admin_client_organization_contact_deactivation_path(organization, accepted)
    expect(response).to have_http_status(:forbidden)

    delete admin_client_organization_contact_deactivation_path(organization, accepted)
    expect(response).to have_http_status(:forbidden)

    post admin_client_organization_contact_deactivation_path(organization, SecureRandom.uuid)
    expect(response).to have_http_status(:forbidden)
    expect(accepted.reload).to be_active
  end

  describe "the contact's portal access" do
    def deactivate(membership)
      sign_in_as(world.admin)
      post admin_client_organization_contact_deactivation_path(membership.client_organization, membership)
      delete logout_path
    end

    it "ends when their only membership is deactivated, and returns on reactivation" do
      contact = world.acme_collaborator
      membership = contact.organization_memberships.sole
      deactivate(membership)

      sign_in_as(contact)
      get client_root_path
      expect(response).to have_http_status(:not_found)

      membership.reload.reactivate!(by: world.admin)

      get client_root_path
      expect(response).to have_http_status(:ok)
    end

    it "keeps access to their other organisation" do
      contact = world.globex_collaborator
      membership = create(:organization_membership, user: contact, client_organization: organization)
      deactivate(membership)

      sign_in_as(contact)
      get client_root_path

      expect(response).to have_http_status(:ok)
      expect(html.at("main").text).to include("Globex Inc")
      expect(html.at("main").text).not_to include("Acme Ltd")
    end
  end
end
