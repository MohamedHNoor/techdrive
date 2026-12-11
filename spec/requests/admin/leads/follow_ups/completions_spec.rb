require "rails_helper"

RSpec.describe "Admin follow-up completion", type: :request do
  def html = Nokogiri::HTML(response.body)

  def complete(follow_up, lead: follow_up.lead, **params) = post(admin_lead_follow_up_completion_path(lead, follow_up), params: params)

  let!(:lead) { create(:lead, contact_name: "Jordan Lee") }
  let!(:follow_up) { create(:follow_up, lead: lead, assigned_to: world.admin, note: "Call back") }

  [ :admin, :staff_leads ].each do |person|
    context "as #{person}" do
      let!(:user) { world.public_send(person) }

      before { sign_in_as(user) }

      it "marks the follow-up done by the signed-in user and returns to the lead's follow-ups" do
        freeze_time do
          complete(follow_up)

          expect(response).to redirect_to(admin_lead_path(lead, anchor: "follow-ups"))
          expect(flash[:notice]).to eq("Follow-up marked done.")
          expect(follow_up.reload).to have_attributes(completed_at: Time.current, completed_by: user)
        end

        follow_redirect!
        expect(html.at("main ol[aria-label='Open follow-ups']")).to be_nil
        expect(html.at("main ol[aria-label='Done follow-ups'] > li").text.squish).to include("Done by #{user.name}", "Call back")
      end

      it "changes nothing when it is already done" do
        complete(follow_up)

        expect { complete(follow_up) }.not_to change { follow_up.reload.attributes }
        expect(flash[:notice]).to eq("This follow-up was already done.")
      end

      it "returns to My follow-ups when asked, and ignores any other destination" do
        complete(follow_up, return_to: "my_follow_ups")
        expect(response).to redirect_to(admin_follow_ups_path)

        other = create(:follow_up, lead: lead, assigned_to: world.admin)
        complete(other, return_to: "https://evil.example/")
        expect(response).to redirect_to(admin_lead_path(lead, anchor: "follow-ups"))
      end

      it "refuses an archived lead until it is restored" do
        lead.archive!(by: user)

        complete(follow_up)

        expect(response).to redirect_to(admin_lead_path(lead, anchor: "follow-ups"))
        expect(flash[:alert]).to eq("Restore this lead before changing its follow-ups.")
        expect(follow_up.reload).not_to be_done
      end

      it "answers 404 for another lead's follow-up or an unknown one" do
        other_lead = create(:lead)

        complete(follow_up, lead: other_lead)
        expect(response).to have_http_status(:not_found)

        post admin_lead_follow_up_completion_path(lead, SecureRandom.uuid)
        expect(response).to have_http_status(:not_found)
        expect(follow_up.reload).not_to be_done
      end
    end
  end

  it "lets staff who cannot manage leads mark done follow-ups on their own leads, and answers 404 for any other" do
    lead.update_columns(assigned_to_id: world.staff_sam.id)
    elsewhere = create(:follow_up)
    sign_in_as(world.staff_sam)

    complete(follow_up)
    expect(follow_up.reload).to have_attributes(completed_by: world.staff_sam)

    complete(elsewhere)
    expect(response).to have_http_status(:not_found)
    expect(elsewhere.reload).not_to be_done
  end

  it "refuses client users with 403 and changes nothing" do
    sign_in_as(world.acme_owner)

    complete(follow_up)

    expect(response).to have_http_status(:forbidden)
    expect(follow_up.reload).not_to be_done
  end
end
