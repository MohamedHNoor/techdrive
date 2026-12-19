require "rails_helper"

RSpec.describe "Admin lead stage changes", type: :request do
  let!(:lead) { create(:lead, contact_name: "Priya Patel") }

  def move(stage, **params) = patch(admin_lead_stage_path(lead), params: { lead: { stage: stage }, **params })

  [ :admin, :staff_leads ].each do |person|
    context "as #{person}" do
      let!(:user) { world.public_send(person) }

      before { sign_in_as(user) }

      it "moves the lead, records the move and returns to the lead's page" do
        freeze_time do
          expect { move("contacted") }.to change(LeadActivity, :count).by(1)

          expect(response).to redirect_to(admin_lead_path(lead))
          expect(flash[:notice]).to eq("Moved Priya Patel to Contacted.")
          expect(flash[:scroll_to]).to be_nil
          expect(lead.reload.stage).to eq("contacted")
          expect(LeadActivity.last).to have_attributes(lead: lead, actor: user, kind: "stage_change", occurred_at: Time.current,
                                                       metadata: { "from" => "new", "to" => "contacted" })
        end
      end

      it "returns to the pipeline, bringing the card into focus, when the move came from there" do
        move("proposal_sent", return_to: "pipeline")

        expect(response).to redirect_to(admin_leads_pipeline_path)
        expect(flash[:notice]).to eq("Moved Priya Patel to Proposal sent.")
        expect(flash[:scroll_to]).to eq("card_lead_#{lead.id}")
      end

      it "ignores any other return address" do
        [ "https://evil.example", "//evil.example", "/admin/staff", "Pipeline", [ "pipeline" ] ].each do |return_to|
          move("qualified", return_to: return_to)

          expect(response).to redirect_to(admin_lead_path(lead))
          expect(flash[:scroll_to]).to be_nil
        end
      end

      it "changes nothing for the stage the lead is already in" do
        expect { move("new") }.not_to change(LeadActivity, :count)

        expect(response).to redirect_to(admin_lead_path(lead))
        expect(flash[:notice]).to eq("Priya Patel is already in New.")
      end

      it "changes nothing for a stage that isn't in the list" do
        [ "archived", "", "NEW", " won" ].each do |stage|
          expect { move(stage) }.not_to change { [ lead.reload.stage, LeadActivity.count ] }

          expect(response).to redirect_to(admin_lead_path(lead))
          expect(flash[:alert]).to eq("Choose a stage from the list.")
        end
      end

      it "answers 400 without a stage, or with a list of them" do
        patch admin_lead_stage_path(lead), params: { stage: "won" }
        expect(response).to have_http_status(:bad_request)

        patch admin_lead_stage_path(lead), params: { lead: { stage: [ "won" ] } }
        expect(response).to have_http_status(:bad_request)

        expect(lead.reload.stage).to eq("new")
      end

      it "sends Lost to the Mark as lost page, changing nothing yet" do
        expect { move("lost") }.not_to change { [ lead.reload.stage, LeadActivity.count ] }
        expect(response).to redirect_to(new_admin_lead_loss_path(lead))

        move("lost", return_to: "pipeline")
        expect(response).to redirect_to(new_admin_lead_loss_path(lead, return_to: "pipeline"))
      end

      it "moves a Lost lead to another stage, clearing its reason" do
        lead.update!(stage: "lost", lost_reason: "Went quiet")

        move("negotiation")

        expect(flash[:notice]).to eq("Moved Priya Patel to Negotiation.")
        expect(lead.reload).to have_attributes(stage: "negotiation", lost_reason: nil)
      end

      it "refuses to move an archived lead" do
        lead.archive!(by: user)

        expect { move("won", return_to: "pipeline") }.not_to change { [ lead.reload.stage, LeadActivity.count ] }

        expect(response).to redirect_to(admin_leads_pipeline_path)
        expect(flash[:alert]).to eq("Restore this lead before changing its stage.")
      end

      it "refuses to move a converted lead, from the pipeline or its page, and to send it to Mark as lost" do
        lead.update!(stage: "won", converted_at: Time.current, converted_by: user, client_organization: world.acme)

        expect { move("negotiation", return_to: "pipeline") }.not_to change { [ lead.reload.stage, LeadActivity.count ] }
        expect(response).to redirect_to(admin_leads_pipeline_path)
        expect(flash[:alert]).to eq("A converted lead stays Won.")

        move("lost")
        expect(response).to redirect_to(admin_lead_path(lead))
        expect(flash[:alert]).to eq("A converted lead stays Won.")
      end

      it "ignores everything but the stage" do
        move("won", lead: { stage: "won", lost_reason: "Nope", archived_at: Time.current, contact_name: "Changed" })

        expect(lead.reload).to have_attributes(stage: "won", lost_reason: nil, archived_at: nil, contact_name: "Priya Patel")
      end

      it "answers 404 for a lead that does not exist" do
        patch admin_lead_stage_path(SecureRandom.uuid), params: { lead: { stage: "won" } }

        expect(response).to have_http_status(:not_found)
      end
    end
  end

  describe "staff who cannot manage leads" do
    before { sign_in_as(world.staff_sam) }

    it "move a lead assigned to them" do
      lead.update_columns(assigned_to_id: world.staff_sam.id)

      move("won")

      expect(response).to redirect_to(admin_lead_path(lead))
      expect(lead.reload.stage).to eq("won")
      expect(lead.lead_activities.sole.actor).to eq(world.staff_sam)
    end

    it "get 404 for any other lead, and change nothing" do
      expect { move("won") }.not_to change { lead.reload.stage }
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "refusals" do
    it "refuses client users with 403, even for a lead that does not exist" do
      sign_in_as(world.acme_owner)

      expect { move("won") }.not_to change { lead.reload.stage }
      expect(response).to have_http_status(:forbidden)

      patch admin_lead_stage_path(SecureRandom.uuid), params: { lead: { stage: "won" } }
      expect(response).to have_http_status(:forbidden)
    end

    it "redirects signed-out visitors to sign in" do
      move("won")

      expect(response).to redirect_to(login_path)
      expect(lead.reload.stage).to eq("new")
    end
  end
end
