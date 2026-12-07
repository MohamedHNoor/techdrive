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
