require "rails_helper"

RSpec.describe "Admin client organisation archive", type: :request do
  let(:organization) { create(:client_organization, name: "Harbour & Co.") }

  [ :admin, :staff_leads ].each do |person|
    context "as #{person}" do
      before { sign_in_as(world.public_send(person)) }

      it "archives once, then restores once, returning to the overview each time" do
        freeze_time do
          post admin_client_organization_archive_path(organization)

          expect(response).to redirect_to(admin_client_organization_path(organization))
          expect(flash[:notice]).to eq("Archived Harbour & Co..")
          expect(organization.reload).to have_attributes(status: "archived", archived_at: Time.current)
        end

        travel 1.hour
        expect { post admin_client_organization_archive_path(organization) }.not_to change { organization.reload.archived_at }
        expect(response).to redirect_to(admin_client_organization_path(organization))

        delete admin_client_organization_archive_path(organization)
        expect(response).to redirect_to(admin_client_organization_path(organization))
        expect(flash[:notice]).to eq("Restored Harbour & Co..")
        expect(organization.reload).to have_attributes(status: "active", archived_at: nil)

        expect { delete admin_client_organization_archive_path(organization) }.not_to change { organization.reload.updated_at }
      end

      it "keeps the contacts' portal access when archiving" do
        owner = create(:organization_membership, client_organization: organization, role: "owner").user

        post admin_client_organization_archive_path(organization)

        expect(owner.reload).to be_client
      end

      it "answers 404 for an organisation that does not exist" do
        post admin_client_organization_archive_path(SecureRandom.uuid)
        expect(response).to have_http_status(:not_found)

        delete admin_client_organization_archive_path(SecureRandom.uuid)
        expect(response).to have_http_status(:not_found)
      end
    end
  end

  it "refuses staff who cannot manage leads with 403, and changes nothing" do
    sign_in_as(world.staff_sam)

    post admin_client_organization_archive_path(organization)
    expect(response).to have_http_status(:forbidden)
    expect(organization.reload).to be_active

    organization.archive!
    delete admin_client_organization_archive_path(organization)
    expect(response).to have_http_status(:forbidden)
    expect(organization.reload).to be_archived
  end
end
