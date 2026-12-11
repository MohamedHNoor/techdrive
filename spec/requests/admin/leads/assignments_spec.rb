require "rails_helper"

RSpec.describe "Admin lead assignment", type: :request do
  let!(:lead) { create(:lead, contact_name: "Priya Patel") }

  def html = Nokogiri::HTML(response.body)

  def assign(assigned_to_id) = patch(admin_lead_assignment_path(lead), params: { lead: { assigned_to_id: assigned_to_id } })

  [ :admin, :staff_leads ].each do |person|
    context "as #{person}" do
      let!(:user) { world.public_send(person) }

      before { sign_in_as(user) }

      it "assigns an unassigned lead, records it and returns to the lead's page" do
        freeze_time do
          expect { assign(world.staff_sam.id) }.to change(LeadActivity, :count).by(1)

          expect(response).to redirect_to(admin_lead_path(lead))
          expect(flash[:notice]).to eq("Assigned Priya Patel to Sam Staff.")
          expect(lead.reload.assigned_to).to eq(world.staff_sam)
          expect(LeadActivity.last).to have_attributes(
            lead: lead, actor: user, kind: "assignment", occurred_at: Time.current, body: nil,
            metadata: { "from_id" => nil, "from_name" => nil, "to_id" => world.staff_sam.id, "to_name" => "Sam Staff" })
        end
      end

      it "notifies someone else they were assigned the lead, once it is saved" do
        expect { assign(world.staff_sam.id) }
          .to have_enqueued_job(NotificationJob).with("lead.assigned", lead, actor: user, recipient: world.staff_sam).exactly(:once)

        lead.update!(assigned_to: world.staff_alex)
        expect { assign(world.staff_sam.id) }.to have_enqueued_job(NotificationJob).exactly(:once)
      end

      it "notifies no one of unassigning, assigning yourself, or a change that didn't happen" do
        expect { assign(user.id) }.not_to have_enqueued_job
        expect { assign(user.id) }.not_to have_enqueued_job
        expect { assign("") }.not_to have_enqueued_job
        expect { assign("") }.not_to have_enqueued_job
        expect { assign("not-an-id") }.not_to have_enqueued_job

        lead.archive!(by: user)
        expect { assign(world.staff_sam.id) }.not_to have_enqueued_job
      end

      it "reassigns a lead to someone else" do
        lead.update!(assigned_to: world.staff_sam)

        expect { assign(world.staff_alex.id) }.to change(LeadActivity, :count).by(1)

        expect(flash[:notice]).to eq("Assigned Priya Patel to Alex Staff.")
        expect(lead.reload.assigned_to).to eq(world.staff_alex)
        expect(LeadActivity.last.metadata).to eq(
          "from_id" => world.staff_sam.id, "from_name" => "Sam Staff", "to_id" => world.staff_alex.id, "to_name" => "Alex Staff")
      end

      it "assigns the lead to the person assigning it" do
        assign(user.id)

        expect(flash[:notice]).to eq("Assigned Priya Patel to #{user.name}.")
        expect(lead.reload.assigned_to).to eq(user)
      end

      it "unassigns a lead with a blank choice" do
        lead.update!(assigned_to: world.staff_sam)

        expect { assign("") }.to change(LeadActivity, :count).by(1)

        expect(response).to redirect_to(admin_lead_path(lead))
        expect(flash[:notice]).to eq("Unassigned Priya Patel.")
        expect(lead.reload.assigned_to).to be_nil
        expect(LeadActivity.last.metadata).to eq(
          "from_id" => world.staff_sam.id, "from_name" => "Sam Staff", "to_id" => nil, "to_name" => nil)
      end

      it "changes nothing for the person already assigned" do
        lead.update!(assigned_to: world.staff_sam)

        expect { assign(world.staff_sam.id) }.not_to change(LeadActivity, :count)

        expect(response).to redirect_to(admin_lead_path(lead))
        expect(flash[:notice]).to eq("Priya Patel is already assigned to Sam Staff.")
      end

      it "changes nothing when unassigning an unassigned lead" do
        expect { assign("") }.not_to change(LeadActivity, :count)

        expect(response).to redirect_to(admin_lead_path(lead))
        expect(flash[:notice]).to eq("Priya Patel is already unassigned.")
      end

      it "changes nothing for anyone who isn't in the list, or an id that is no id at all" do
        lead.update!(assigned_to: world.staff_sam)
        deactivated = create(:user, :staff, :deactivated)
        ended = create(:user, :staff).tap { it.staff_membership.update!(deactivated_at: Time.current) }

        [ deactivated.id, ended.id, world.acme_owner.id, SecureRandom.uuid, "not-an-id", "1", " " + world.staff_alex.id ].each do |id|
          expect { assign(id) }.not_to change { [ lead.reload.assigned_to_id, LeadActivity.count ] }

          expect(response).to redirect_to(admin_lead_path(lead))
          expect(flash[:alert]).to eq("Choose someone from the list.")
        end
      end

      it "keeps an assignee deactivated since when the form comes back unchanged, but refuses any other" do
        gone = create(:user, :staff, name: "Dee Gone")
        lead.update!(assigned_to: gone)
        gone.update!(deactivated_at: Time.current)
        other = create(:user, :staff).tap { it.update!(deactivated_at: Time.current) }

        expect { assign(gone.id) }.not_to change { [ lead.reload.assigned_to_id, LeadActivity.count ] }
        expect(response).to redirect_to(admin_lead_path(lead))
        expect(flash[:notice]).to eq("Priya Patel is already assigned to Dee Gone.")
        expect(NotificationJob).not_to have_been_enqueued

        expect { assign(other.id) }.not_to change { lead.reload.assigned_to_id }
        expect(flash[:alert]).to eq("Choose someone from the list.")

        assign(world.staff_sam.id)
        expect(flash[:notice]).to eq("Assigned Priya Patel to Sam Staff.")
        expect(LeadActivity.last.metadata).to include("from_id" => gone.id, "from_name" => "Dee Gone", "to_id" => world.staff_sam.id)
      end

      it "answers 400 without a choice, or with a list of them" do
        patch admin_lead_assignment_path(lead), params: { assigned_to_id: world.staff_sam.id }
        expect(response).to have_http_status(:bad_request)

        patch admin_lead_assignment_path(lead), params: { lead: { assigned_to_id: [ world.staff_sam.id ] } }
        expect(response).to have_http_status(:bad_request)

        expect(lead.reload.assigned_to).to be_nil
      end

      it "refuses to assign or unassign an archived lead" do
        lead.update!(assigned_to: world.staff_sam)
        lead.archive!(by: user)

        [ world.staff_alex.id, world.staff_sam.id, "" ].each do |id|
          expect { assign(id) }.not_to change { [ lead.reload.assigned_to_id, LeadActivity.count ] }

          expect(response).to redirect_to(admin_lead_path(lead))
          expect(flash[:alert]).to eq("Restore this lead before assigning it.")
        end
      end

      it "ignores everything but the assignee" do
        patch admin_lead_assignment_path(lead), params: {
          lead: { assigned_to_id: world.staff_sam.id, stage: "won", archived_at: Time.current, contact_name: "Changed" }
        }

        expect(lead.reload).to have_attributes(assigned_to: world.staff_sam, stage: "new", archived_at: nil, contact_name: "Priya Patel")
      end

      it "answers 404 for a lead that does not exist, or a malformed lead id" do
        patch admin_lead_assignment_path(SecureRandom.uuid), params: { lead: { assigned_to_id: world.staff_sam.id } }
        expect(response).to have_http_status(:not_found)

        patch admin_lead_assignment_path("not-an-id"), params: { lead: { assigned_to_id: world.staff_sam.id } }
        expect(response).to have_http_status(:not_found)
      end
    end
  end

  it "shows HTML in names as text in the notice, the header and the timeline" do
    sign_in_as(world.admin)
    person = create(:user, :staff, name: "<script>alert(1)</script> Sam")
    lead.update!(contact_name: "<b>Bold</b> Lead")

    assign(person.id)
    expect(flash[:notice]).to eq("Assigned <b>Bold</b> Lead to <script>alert(1)</script> Sam.")
    follow_redirect!

    expect(response.body).not_to include("<script>alert(1)</script>", "<b>Bold</b>")
    expect(html.css("main script, main b")).to be_empty
    expect(html.at("body").text).to include("Assigned <b>Bold</b> Lead to <script>alert(1)</script> Sam.")
    expect(html.at("main").text.squish).to include("Assigned to <script>alert(1)</script> Sam")
    expect(html.at("main ol[aria-label='Activity'] > li").text.squish).to start_with("Assigned to <script>alert(1)</script> Sam Avery Admin")
    expect(html.at("main select#lead_assigned_to_id option[selected]").text).to eq("<script>alert(1)</script> Sam")
  end

  describe "refusals" do
    it "refuses staff who cannot manage leads with 403, even for their own lead or one that does not exist" do
      sign_in_as(world.staff_sam)
      lead.update!(assigned_to: world.staff_sam)

      expect { assign(world.staff_alex.id) }.not_to change { lead.reload.assigned_to_id }
      expect(response).to have_http_status(:forbidden)

      patch admin_lead_assignment_path(create(:lead)), params: { lead: { assigned_to_id: world.staff_sam.id } }
      expect(response).to have_http_status(:forbidden)

      patch admin_lead_assignment_path(SecureRandom.uuid), params: { lead: { assigned_to_id: world.staff_sam.id } }
      expect(response).to have_http_status(:forbidden)
    end

    it "refuses client users with 403" do
      sign_in_as(world.acme_owner)

      expect { assign(world.staff_sam.id) }.not_to change { lead.reload.assigned_to_id }
      expect(response).to have_http_status(:forbidden)
    end

    it "redirects signed-out visitors to sign in" do
      assign(world.staff_sam.id)

      expect(response).to redirect_to(login_path)
      expect(lead.reload.assigned_to).to be_nil
    end
  end
end
