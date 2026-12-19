require "rails_helper"

RSpec.describe "Admin Mark as lost", type: :request do
  def html = Nokogiri::HTML(response.body)

  let!(:lead) { create(:lead, contact_name: "Priya Patel") }

  def mark_lost(reason, **params) = post(admin_lead_loss_path(lead), params: { lead: { lost_reason: reason }, **params })

  [ :admin, :staff_leads ].each do |person|
    context "as #{person}" do
      let!(:user) { world.public_send(person) }

      before { sign_in_as(user) }

      it "asks why the lead was lost" do
        get new_admin_lead_loss_path(lead)

        expect(response).to have_http_status(:ok)
        expect(html.at("main h1").text).to eq("Mark Priya Patel as lost")
        expect(html.css("main nav[aria-label='Breadcrumb'] li").map { it.text.squish }).to eq([ "Leads", "Priya Patel", "Mark as lost" ])
        field = html.at("main form input#lead_lost_reason")
        expect(field.attributes.slice("type", "required", "maxlength").transform_values(&:value))
          .to eq("type" => "text", "required" => "required", "maxlength" => "300")
        expect(field["aria-describedby"]).to eq("lead_lost_reason_hint")
        expect(html.at("label[for='lead_lost_reason']").text.squish).to eq("Why was this lead lost?")
        expect(html.at("#lead_lost_reason_hint").text.squish)
          .to eq("Only TechDrive staff can see this. For example, chose another agency.")
        expect(html.at("main form")["action"]).to eq(admin_lead_loss_path(lead))
        expect(html.at("main form input[name='return_to']")).to be_nil
        expect(html.at("main a:contains('Cancel')")["href"]).to eq(admin_lead_path(lead))
        expect(html.at("#app-sidebar a[aria-current='page']").text.squish).to eq("Leads")
      end

      it "carries a pipeline origin through the form and the Cancel link" do
        get new_admin_lead_loss_path(lead, return_to: "pipeline")

        expect(html.css("main form input[name='return_to']").map { it["value"] }).to eq([ "pipeline" ])
        expect(html.at("main a:contains('Cancel')")["href"]).to eq(admin_leads_pipeline_path)

        get new_admin_lead_loss_path(lead, return_to: "https://evil.example")
        expect(html.at("main form input[name='return_to']")).to be_nil
        expect(html.at("main a:contains('Cancel')")["href"]).to eq(admin_lead_path(lead))
      end

      it "marks the lead lost with its reason, records it and returns to the lead's page" do
        freeze_time do
          expect { mark_lost("  Chose another agency.  ") }.to change(LeadActivity, :count).by(1)

          expect(response).to redirect_to(admin_lead_path(lead))
          expect(flash[:notice]).to eq("Marked Priya Patel as lost.")
          expect(lead.reload).to have_attributes(stage: "lost", lost_reason: "Chose another agency.")
          expect(LeadActivity.last).to have_attributes(actor: user, kind: "stage_change", occurred_at: Time.current, body: "Chose another agency.",
                                                       metadata: { "from" => "new", "to" => "lost" })
        end
      end

      it "returns to the pipeline, bringing the card into focus, when it came from there" do
        mark_lost("No budget", return_to: "pipeline")

        expect(response).to redirect_to(admin_leads_pipeline_path)
        expect(flash[:scroll_to]).to eq("card_lead_#{lead.id}")
      end

      it "removes NUL characters from the reason" do
        mark_lost("No\u0000 budget")

        expect(lead.reload.lost_reason).to eq("No budget")
      end

      it "keeps the reason out of the request log" do
        mark_lost("Private reason")

        expect(request.filtered_parameters.dig("lead", "lost_reason")).to eq("[FILTERED]")
      end

      it "shows the error and changes nothing for a blank or too long reason" do
        { " \n " => "Lost reason can't be blank", "\u0000" => "Lost reason can't be blank",
          "a" * 301 => "Lost reason is too long (maximum is 300 characters)" }.each do |reason, message|
          expect { mark_lost(reason, return_to: "pipeline") }.not_to change { [ lead.reload.stage, LeadActivity.count ] }

          expect(response).to have_http_status(:unprocessable_content)
          expect(html.at("main [role=alert]").text.squish).to include(message)
          expect(html.at("main [role=alert] a")["href"]).to eq("#lead_lost_reason")
          expect(html.at("#lead_lost_reason_error").text.squish).to eq(message)
          expect(html.at("main form input#lead_lost_reason")["aria-invalid"]).to eq("true")
          expect(html.css("main form input[name='return_to']").map { it["value"] }).to eq([ "pipeline" ])
        end
      end

      it "sends a lead that is already Lost back, changing nothing" do
        lead.update!(stage: "lost", lost_reason: "Went quiet")

        get new_admin_lead_loss_path(lead)
        expect(response).to redirect_to(admin_lead_path(lead))
        expect(flash[:notice]).to eq("Priya Patel is already in Lost.")

        expect { mark_lost("Another reason", return_to: "pipeline") }.not_to change { [ lead.reload.lost_reason, LeadActivity.count ] }
        expect(response).to redirect_to(admin_leads_pipeline_path)
      end

      it "sends an archived lead back, changing nothing" do
        lead.archive!(by: user)

        get new_admin_lead_loss_path(lead)
        expect(response).to redirect_to(admin_lead_path(lead))
        expect(flash[:alert]).to eq("Restore this lead before changing its stage.")

        expect { mark_lost("No budget") }.not_to change { [ lead.reload.stage, LeadActivity.count ] }
        expect(flash[:alert]).to eq("Restore this lead before changing its stage.")
      end

      it "sends a converted lead back, changing nothing" do
        lead.update!(stage: "won", converted_at: Time.current, converted_by: user, client_organization: world.acme)

        get new_admin_lead_loss_path(lead)
        expect(response).to redirect_to(admin_lead_path(lead))
        expect(flash[:alert]).to eq("A converted lead stays Won.")

        expect { mark_lost("No budget") }.not_to change { [ lead.reload.stage, LeadActivity.count ] }
        expect(flash[:alert]).to eq("A converted lead stays Won.")
      end

      it "shows HTML in a lead's name as text" do
        lead.update!(contact_name: "<script>alert(1)</script>")

        get new_admin_lead_loss_path(lead)

        expect(response.body).not_to include("<script>alert(1)</script>")
        expect(html.at("main h1").text).to eq("Mark <script>alert(1)</script> as lost")
      end

      it "answers 404 for a lead that does not exist" do
        get new_admin_lead_loss_path(SecureRandom.uuid)
        expect(response).to have_http_status(:not_found)

        post admin_lead_loss_path(SecureRandom.uuid), params: { lead: { lost_reason: "No budget" } }
        expect(response).to have_http_status(:not_found)
      end
    end
  end

  describe "staff who cannot manage leads" do
    before { sign_in_as(world.staff_sam) }

    it "mark a lead assigned to them as lost" do
      lead.update_columns(assigned_to_id: world.staff_sam.id)

      get new_admin_lead_loss_path(lead)
      expect(response).to have_http_status(:ok)

      mark_lost("No budget")
      expect(lead.reload).to have_attributes(stage: "lost", lost_reason: "No budget")
    end

    it "get 404 for any other lead, and change nothing" do
      get new_admin_lead_loss_path(lead)
      expect(response).to have_http_status(:not_found)

      expect { mark_lost("No budget") }.not_to change { lead.reload.stage }
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "refusals" do
    it "refuses client users with 403, even for a lead that does not exist" do
      sign_in_as(world.acme_owner)

      get new_admin_lead_loss_path(lead)
      expect(response).to have_http_status(:forbidden)

      expect { mark_lost("No budget") }.not_to change { lead.reload.stage }
      expect(response).to have_http_status(:forbidden)

      get new_admin_lead_loss_path(SecureRandom.uuid)
      expect(response).to have_http_status(:forbidden)
    end
  end
end
