require "rails_helper"

RSpec.describe "Admin lead notes", type: :request do
  def html = Nokogiri::HTML(response.body)

  let!(:lead) { create(:lead, contact_name: "Jordan Lee") }

  [ :admin, :staff_leads ].each do |person|
    context "as #{person}" do
      let!(:user) { world.public_send(person) }

      before { sign_in_as(user) }

      it "adds a note by the signed-in user, now, and shows it on the timeline" do
        freeze_time do
          expect {
            post admin_lead_activities_path(lead), params: { lead_activity: { body: "  Called back.\nWants a quote.  " } }
          }.to change(LeadActivity, :count).by(1)

          expect(response).to redirect_to(admin_lead_path(lead, anchor: "activity"))
          expect(LeadActivity.last).to have_attributes(lead: lead, actor: user, kind: "note", occurred_at: Time.current,
                                                       body: "Called back.\nWants a quote.", metadata: {})
        end

        follow_redirect!
        expect(html.at("[role=status]").text.squish).to include("Note added.")
        heading = html.at("main h2#activity")
        expect([ heading["data-controller"], heading["tabindex"] ]).to eq([ "scroll-into-view", "-1" ])
        entry = html.at("main ol[aria-label='Activity'] > li")
        expect(entry.text.squish).to include("Note", user.name, "Called back.")
      end

      it "ignores everything but the note's text" do
        other_lead = create(:lead)

        post admin_lead_activities_path(lead), params: { lead_activity: {
          body: "Just text.", kind: "system", actor_id: world.staff_sam.id, lead_id: other_lead.id,
          occurred_at: "2020-01-01T00:00:00Z", metadata: { from: "new" } } }

        expect(LeadActivity.last).to have_attributes(lead: lead, actor: user, kind: "note", metadata: {})
        expect(LeadActivity.last.occurred_at).to be_within(1.minute).of(Time.current)
      end

      it "removes NUL characters from a note" do
        post admin_lead_activities_path(lead), params: { lead_activity: { body: "Called\u0000 back." } }

        expect(response).to redirect_to(admin_lead_path(lead, anchor: "activity"))
        expect(LeadActivity.last.body).to eq("Called back.")
      end

      it "keeps the note's text out of the request log" do
        post admin_lead_activities_path(lead), params: { lead_activity: { body: "Private note." } }

        expect(request.filtered_parameters.dig("lead_activity", "body")).to eq("[FILTERED]")
      end

      it "shows the error and adds nothing for a blank or too long note" do
        [ " \n ", "\u0000", "a" * 5_001 ].each do |body|
          expect {
            post admin_lead_activities_path(lead), params: { lead_activity: { body: body } }
          }.not_to change(LeadActivity, :count)

          expect(response).to have_http_status(:unprocessable_content)
          expect(html.at("main h1").text).to eq("Jordan Lee")
          expect(html.at("[role=alert]").text.squish).to match(/Note (can't be blank|is too long)/)
          expect(html.at("textarea#lead_activity_body")["aria-invalid"]).to eq("true")
          expect(html.at("#app-sidebar a[aria-current='page']").text.squish).to eq("Leads")
        end
      end

      it "answers 404 for a lead that does not exist" do
        post admin_lead_activities_path(SecureRandom.uuid), params: { lead_activity: { body: "Hello" } }

        expect(response).to have_http_status(:not_found)
      end
    end
  end

  it "lets staff who cannot manage leads add a note to a lead assigned to them, and answers 404 for any other" do
    sign_in_as(world.staff_sam)
    lead.update_columns(assigned_to_id: world.staff_sam.id)
    other = create(:lead)

    expect {
      post admin_lead_activities_path(lead), params: { lead_activity: { body: "Called back" } }
    }.to change(LeadActivity, :count).by(1)
    expect(response).to redirect_to(admin_lead_path(lead, anchor: "activity"))
    expect(LeadActivity.last).to have_attributes(lead: lead, actor: world.staff_sam, body: "Called back")

    expect {
      post admin_lead_activities_path(other), params: { lead_activity: { body: "Hello" } }
    }.not_to change(LeadActivity, :count)
    expect(response).to have_http_status(:not_found)
  end

  it "refuses client users with 403 and adds nothing, even for a lead that does not exist" do
    sign_in_as(world.acme_owner)

    expect {
      post admin_lead_activities_path(lead), params: { lead_activity: { body: "Hello" } }
    }.not_to change(LeadActivity, :count)
    expect(response).to have_http_status(:forbidden)

    post admin_lead_activities_path(SecureRandom.uuid), params: { lead_activity: { body: "Hello" } }
    expect(response).to have_http_status(:forbidden)
  end

  it "redirects signed-out visitors to sign in and adds nothing" do
    expect {
      post admin_lead_activities_path(lead), params: { lead_activity: { body: "Hello" } }
    }.not_to change(LeadActivity, :count)

    expect(response).to redirect_to(login_path)
  end
end
