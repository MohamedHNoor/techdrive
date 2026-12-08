require "rails_helper"

RSpec.describe "Admin client organisation contacts", type: :request do
  def html = Nokogiri::HTML(response.body)

  let(:organization) { create(:client_organization, name: "Harbour & Co.") }

  def contact(name, **attributes)
    user = create(:user, name: name, email_address: "#{name.parameterize}@harbour.example")
    create(:organization_membership, user: user, client_organization: organization, **attributes)
  end

  [ :admin, :staff_leads ].each do |person|
    context "as #{person}" do
      before { sign_in_as(world.public_send(person)) }

      it "lists owners first, then everyone by name, with role, flags and status" do
        contact("Zoe Owner", role: "owner")
        contact("Cara Collaborator")
        contact("Bea Billing", billing_contact: true, approver: true)
        contact("Dan Departed", deactivated_at: Time.current)
        create(:user, name: "Ian Invited", email_address: "ian@harbour.example", invitation_accepted_at: nil).then do |user|
          create(:organization_membership, user: user, client_organization: organization)
        end
        create(:organization_membership, client_organization: create(:client_organization))

        get admin_client_organization_contacts_path(organization)

        expect(response).to have_http_status(:ok)
        cells = html.css("main table tbody tr").map { |row| [ row.at("th").text.squish, *row.css("td").map { it.text.squish } ] }
        expect(cells).to eq([
          [ "Zoe Owner", "zoe-owner@harbour.example", "Owner", "Billing contact and Approver", "Active" ],
          [ "Bea Billing", "bea-billing@harbour.example", "Collaborator", "Billing contact and Approver", "Active" ],
          [ "Cara Collaborator", "cara-collaborator@harbour.example", "Collaborator", "None", "Active" ],
          [ "Dan Departed", "dan-departed@harbour.example", "Collaborator", "None", "Deactivated" ],
          [ "Ian Invited", "ian@harbour.example", "Collaborator", "None", "Invited" ]
        ])
        expect(html.at("main h1").text).to eq("Harbour & Co.")
        expect(html.at("nav[aria-label='Client sections'] [aria-current=page]").text).to eq("Contacts")
        expect(html.at("#app-sidebar nav a[aria-current=page]").text.squish).to eq("Clients")
      end

      it "shows a contact whose account is deactivated as deactivated" do
        contact("Gone Account").user.update!(deactivated_at: Time.current)

        get admin_client_organization_contacts_path(organization)

        expect(html.at("main table tbody tr td:last-child").text.squish).to eq("Deactivated")
      end

      it "shows an empty state with no contacts" do
        get admin_client_organization_contacts_path(organization)

        expect(html.at("main table")).to be_nil
        expect(html.at("main h2").text).to eq("No contacts yet")
      end

      it "shows names as text" do
        contact("<b>Bold</b> Name")

        get admin_client_organization_contacts_path(organization)

        expect(response.body).not_to include("<b>Bold</b>")
        expect(html.at("main table tbody th").text).to eq("<b>Bold</b> Name")
      end

      it "answers 404 for an organisation that does not exist" do
        get admin_client_organization_contacts_path(SecureRandom.uuid)

        expect(response).to have_http_status(:not_found)
      end
    end
  end

  it "refuses staff who cannot manage leads with 403" do
    sign_in_as(world.staff_sam)

    get admin_client_organization_contacts_path(organization)
    expect(response).to have_http_status(:forbidden)

    get admin_client_organization_contacts_path(SecureRandom.uuid)
    expect(response).to have_http_status(:forbidden)
  end
end

RSpec.describe "Admin client organisation contact invitations", type: :request do
  def html = Nokogiri::HTML(response.body)

  let(:organization) { world.acme }
  let(:invite_params) do
    { contact: { name: "Casey Client", email_address: "casey@example.test", role: "collaborator", billing_contact: "1", approver: "0" } }
  end

  [ :admin, :staff_leads ].each do |person|
    context "as #{person}" do
      let(:inviter) { world.public_send(person) }

      before { sign_in_as(inviter) }

      it "offers the invite action on the Contacts tab, with and without contacts" do
        get admin_client_organization_contacts_path(organization)
        expect(html.at("main a[href='#{new_admin_client_organization_contact_path(organization)}']").text.squish).to eq("Invite contact")

        world.acme_owner
        get admin_client_organization_contacts_path(organization)
        expect(html.at("main a[href='#{new_admin_client_organization_contact_path(organization)}']").text.squish).to eq("Invite contact")
      end

      it "shows the invite form with collaborator chosen" do
        get new_admin_client_organization_contact_path(organization)

        expect(response).to have_http_status(:ok)
        expect(html.at("main h1").text).to eq("Invite contact")
        expect(html.at("select[name='contact[role]'] option[selected]")["value"]).to eq("collaborator")
        expect(html.css("input[type=checkbox][name^='contact[']").map { it["name"] })
          .to eq([ "contact[billing_contact]", "contact[approver]" ])
      end

      it "invites a new contact and emails them a link" do
        expect { post admin_client_organization_contacts_path(organization), params: invite_params }
          .to change(OrganizationMembership, :count).by(1)
          .and have_enqueued_mail(InvitationMailer, :client_invitation)

        expect(response).to redirect_to(admin_client_organization_contacts_path(organization))
        expect(flash[:notice]).to eq("Invitation sent to casey@example.test.")
        expect(User.find_by!(email_address: "casey@example.test").organization_memberships.sole).to have_attributes(
          client_organization: organization, role: "collaborator", billing_contact: true, approver: false, invited_by: inviter)
      end

      it "adds an existing client account and says they were told" do
        existing = world.globex_collaborator

        post admin_client_organization_contacts_path(organization),
          params: invite_params.deep_merge(contact: { email_address: existing.email_address })

        expect(response).to redirect_to(admin_client_organization_contacts_path(organization))
        expect(flash[:notice]).to eq("Added Globex Collaborator. They've been emailed that they can now see Acme Ltd.")
        expect(existing.client_organizations).to contain_exactly(world.globex, organization)
      end

      it "re-renders with errors on their fields and creates nothing" do
        params = invite_params.deep_merge(contact: { name: "", email_address: world.staff_sam.email_address })

        expect { post admin_client_organization_contacts_path(organization), params: params }
          .not_to change(OrganizationMembership, :count)

        expect(response).to have_http_status(:unprocessable_content)
        expect(html.css("#contact_email_address_error").text).to include("belongs to a TechDrive staff member")
        expect(html.at("#contact_email_address")["aria-invalid"]).to eq("true")
        expect(html.at("select[name='contact[role]'] option[selected]")["value"]).to eq("collaborator")
      end

      it "ignores identifiers and state sent with the form" do
        other = world.globex
        params = invite_params.deep_merge(contact: { user_id: world.acme_owner.id, client_organization_id: other.id,
                                                     invited_by_id: world.staff_sam.id, deactivated_at: Time.current.iso8601 })

        post admin_client_organization_contacts_path(organization), params: params

        membership = User.find_by!(email_address: "casey@example.test").organization_memberships.sole
        expect(membership).to have_attributes(client_organization: organization, invited_by: inviter, deactivated_at: nil)
        expect(other.organization_memberships.where(user: membership.user)).to be_none
      end

      it "answers 404 for an organisation that does not exist" do
        get new_admin_client_organization_contact_path(SecureRandom.uuid)
        expect(response).to have_http_status(:not_found)

        post admin_client_organization_contacts_path(SecureRandom.uuid), params: invite_params
        expect(response).to have_http_status(:not_found)
      end
    end
  end

  context "as staff who cannot manage leads" do
    before { sign_in_as(world.staff_sam) }

    it "refuses the invite form and invitations with 403 before any lookup" do
      get new_admin_client_organization_contact_path(organization)
      expect(response).to have_http_status(:forbidden)

      expect { post admin_client_organization_contacts_path(organization), params: invite_params }
        .not_to change(OrganizationMembership, :count)
      expect(response).to have_http_status(:forbidden)

      post admin_client_organization_contacts_path(SecureRandom.uuid), params: invite_params
      expect(response).to have_http_status(:forbidden)
    end
  end
end

RSpec.describe "Admin client organisation contact editing", type: :request do
  def html = Nokogiri::HTML(response.body)

  let(:organization) { world.acme }
  let(:membership) { world.acme_collaborator.organization_memberships.sole }

  [ :admin, :staff_leads ].each do |person|
    context "as #{person}" do
      let(:editor) { world.public_send(person) }

      before { sign_in_as(editor) }

      it "links each name on the Contacts tab to its edit page" do
        membership

        get admin_client_organization_contacts_path(organization)

        expect(html.at("main table tbody th a")["href"]).to eq(edit_admin_client_organization_contact_path(organization, membership))
      end

      it "shows the contact's details and current access" do
        get edit_admin_client_organization_contact_path(organization, membership)

        expect(response).to have_http_status(:ok)
        expect(html.at("main h1").text).to eq("Acme Collaborator")
        expect(html.at("main").text).to include("collaborator@acme.example.test", "Active")
        expect(html.at("select[name='contact[role]'] option[selected]")["value"]).to eq("collaborator")
        expect(html.at("input[type=checkbox][name='contact[billing_contact]']")["checked"]).to be_nil
      end

      it "changes the role and flags and records what changed" do
        patch admin_client_organization_contact_path(organization, membership),
          params: { contact: { role: "collaborator", billing_contact: "1", approver: "0" } }

        expect(response).to redirect_to(admin_client_organization_contacts_path(organization))
        expect(flash[:notice]).to eq("Saved Acme Collaborator.")
        expect(membership.reload).to have_attributes(billing_contact: true, approver: false)
        expect(AuditLog.where(action: "organization_membership.changed").sole).to have_attributes(actor: editor,
          auditable: membership, client_organization: organization,
          metadata: { "change" => "updated", "changes" => { "billing_contact" => [ false, true ] } })
      end

      it "stores both flags when promoting to owner" do
        patch admin_client_organization_contact_path(organization, membership),
          params: { contact: { role: "owner", billing_contact: "0", approver: "0" } }

        expect(membership.reload).to have_attributes(role: "owner", billing_contact: true, approver: true)
        expect(AuditLog.where(action: "organization_membership.changed").sole.metadata["changes"]).to eq(
          "role" => [ "collaborator", "owner" ], "billing_contact" => [ false, true ], "approver" => [ false, true ])
      end

      it "records nothing when nothing changed" do
        expect {
          patch admin_client_organization_contact_path(organization, membership),
            params: { contact: { role: "collaborator", billing_contact: "0", approver: "0" } }
        }.not_to change(AuditLog, :count)

        expect(response).to redirect_to(admin_client_organization_contacts_path(organization))
      end

      it "re-renders an invalid role with its error and saves nothing" do
        patch admin_client_organization_contact_path(organization, membership), params: { contact: { role: "admin" } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(html.css("#contact_role_error").text).to include("is not included in the list")
        expect(membership.reload.role).to eq("collaborator")
      end

      it "changes only the role and flags, whatever else is sent" do
        other = world.globex
        patch admin_client_organization_contact_path(organization, membership),
          params: { contact: { approver: "1", user_id: world.acme_owner.id, client_organization_id: other.id,
                               invited_by_id: world.staff_sam.id, deactivated_at: Time.current.iso8601,
                               name: "Renamed", email_address: "renamed@example.test" } }

        expect(membership.reload).to have_attributes(approver: true, user: world.acme_collaborator, client_organization: organization,
          invited_by: nil, deactivated_at: nil)
        expect(world.acme_collaborator.reload).to have_attributes(name: "Acme Collaborator",
          email_address: "collaborator@acme.example.test")
      end

      it "answers 404 for another organisation's contact" do
        others = world.globex_collaborator.organization_memberships.sole

        get edit_admin_client_organization_contact_path(organization, others)
        expect(response).to have_http_status(:not_found)

        patch admin_client_organization_contact_path(organization, others), params: { contact: { approver: "1" } }
        expect(response).to have_http_status(:not_found)
        expect(others.reload.approver).to be(false)
      end
    end
  end

  context "as staff who cannot manage leads" do
    before { sign_in_as(world.staff_sam) }

    it "refuses the Contacts tab and editing with 403" do
      membership

      get admin_client_organization_contacts_path(organization)
      expect(response).to have_http_status(:forbidden)

      get edit_admin_client_organization_contact_path(organization, membership)
      expect(response).to have_http_status(:forbidden)

      patch admin_client_organization_contact_path(organization, membership), params: { contact: { approver: "1" } }
      expect(response).to have_http_status(:forbidden)
      expect(membership.reload.approver).to be(false)
    end
  end
end
