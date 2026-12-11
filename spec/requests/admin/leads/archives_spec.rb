require "rails_helper"

RSpec.describe "Admin lead archive", type: :request do
  let!(:lead) { create(:lead, contact_name: "Priya Patel") }

  [ :admin, :staff_leads ].each do |person|
    context "as #{person}" do
      let!(:user) { world.public_send(person) }

      before { sign_in_as(user) }

      it "archives once, then restores once, returning to the lead's page and recording each" do
        freeze_time do
          post admin_lead_archive_path(lead)

          expect(response).to redirect_to(admin_lead_path(lead))
          expect(flash[:notice]).to eq("Archived Priya Patel.")
          expect(lead.reload.archived_at).to eq(Time.current)
        end

        travel 1.hour
        expect { post admin_lead_archive_path(lead) }.not_to change { [ lead.reload.archived_at, LeadActivity.count ] }
        expect(response).to redirect_to(admin_lead_path(lead))

        delete admin_lead_archive_path(lead)
        expect(response).to redirect_to(admin_lead_path(lead))
        expect(flash[:notice]).to eq("Restored Priya Patel.")
        expect(lead.reload.archived_at).to be_nil

        expect { delete admin_lead_archive_path(lead) }.not_to change(LeadActivity, :count)
        expect(lead.lead_activities.map { [ it.kind, it.metadata["event"], it.actor ] })
          .to contain_exactly([ "system", "archived", user ], [ "system", "restored", user ])
      end

      it "keeps the lead's stage and reason" do
        lead.update!(stage: "lost", lost_reason: "Went quiet")

        post admin_lead_archive_path(lead)

        expect(lead.reload).to have_attributes(stage: "lost", lost_reason: "Went quiet")
      end

      it "answers 404 for a lead that does not exist" do
        post admin_lead_archive_path(SecureRandom.uuid)
        expect(response).to have_http_status(:not_found)

        delete admin_lead_archive_path(SecureRandom.uuid)
        expect(response).to have_http_status(:not_found)
      end
    end
  end

  describe "staff who cannot manage leads" do
    before { sign_in_as(world.staff_sam) }

    it "archive and restore a lead assigned to them" do
      lead.update_columns(assigned_to_id: world.staff_sam.id)

      post admin_lead_archive_path(lead)
      expect(lead.reload.archived_at).to be_present

      delete admin_lead_archive_path(lead)
      expect(lead.reload.archived_at).to be_nil
    end

    it "get 404 for any other lead, and change nothing" do
      post admin_lead_archive_path(lead)
      expect(response).to have_http_status(:not_found)
      expect(lead.reload.archived_at).to be_nil

      lead.update_columns(archived_at: Time.current)
      delete admin_lead_archive_path(lead)
      expect(response).to have_http_status(:not_found)
      expect(lead.reload.archived_at).to be_present
    end
  end

  describe "refusals" do
    it "refuses client users with 403, even for a lead that does not exist" do
      sign_in_as(world.acme_owner)

      post admin_lead_archive_path(lead)
      expect(response).to have_http_status(:forbidden)
      expect(lead.reload.archived_at).to be_nil

      lead.update_columns(archived_at: Time.current)
      delete admin_lead_archive_path(lead)
      expect(response).to have_http_status(:forbidden)
      expect(lead.reload.archived_at).to be_present

      post admin_lead_archive_path(SecureRandom.uuid)
      expect(response).to have_http_status(:forbidden)
    end
  end
end
