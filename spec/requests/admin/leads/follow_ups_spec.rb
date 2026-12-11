require "rails_helper"

RSpec.describe "Admin lead follow-ups", type: :request do
  def html = Nokogiri::HTML(response.body)

  def add(lead, **attributes) = post(admin_lead_follow_ups_path(lead), params: { follow_up: attributes })

  let!(:lead) { create(:lead, contact_name: "Jordan Lee") }

  [ :admin, :staff_leads ].each do |person|
    context "as #{person}" do
      let!(:user) { world.public_send(person) }

      before { sign_in_as(user) }

      it "adds a follow-up for someone who can open the lead and shows it on the lead's page" do
        lead.assign(world.staff_sam, by: user)

        expect {
          add(lead, due_at: "2026-12-15T09:30", note: "  Send the revised quote  ", assigned_to_id: world.staff_sam.id)
        }.to change(FollowUp, :count).by(1)

        expect(response).to redirect_to(admin_lead_path(lead, anchor: "follow-ups"))
        expect(flash[:notice]).to eq("Follow-up added for 15 December 2026, 9:30 AM.")
        expect(FollowUp.last).to have_attributes(lead: lead, assigned_to: world.staff_sam, note: "Send the revised quote",
          due_at: Time.zone.local(2026, 12, 15, 9, 30), completed_at: nil, reminder_sent_at: nil)

        follow_redirect!
        heading = html.at("main h2#follow-ups")
        expect([ heading["data-controller"], heading["tabindex"] ]).to eq([ "scroll-into-view", "-1" ])
        item = html.at("main ol[aria-label='Open follow-ups'] > li")
        expect(item.text.squish).to include("15 December 2026, 9:30 AM", "For Sam Staff", "Send the revised quote")
        expect(item.at("time")["datetime"]).to eq("2026-12-15T09:30:00+13:00")
      end

      it "offers the people who can open the lead, the lead's assignee first chosen" do
        lead.assign(world.staff_sam, by: user)
        [ world.admin, world.staff_leads, world.staff_alex ]

        get admin_lead_path(lead)

        select = html.at("select#follow_up_assigned_to_id")
        expect(select.css("option").map(&:text)).to eq([ "Avery Admin", "Lee Leads", "Sam Staff" ])
        expect(select.at("option[selected]").text).to eq("Sam Staff")
      end

      it "chooses the signed-in user when the lead has no assignee" do
        get admin_lead_path(lead)

        expect(html.at("select#follow_up_assigned_to_id option[selected]").text).to eq(user.name)
      end

      it "refuses someone who can't open the lead" do
        [ world.staff_alex.id, create(:user, :client).id, SecureRandom.uuid, "" ].each do |assignee_id|
          expect { add(lead, due_at: "2026-12-15T09:30", assigned_to_id: assignee_id) }.not_to change(FollowUp, :count)

          expect(response).to have_http_status(:unprocessable_content)
          expect(html.at("[role=alert]").text.squish).to match(/Assignee (must be someone who can open this lead|can't be blank)/)
          expect(html.at("select#follow_up_assigned_to_id")["aria-invalid"]).to eq("true")
        end
      end

      it "shows the error and adds nothing for a blank, garbled or out-of-range due time, or a long note" do
        [ { due_at: "" }, { due_at: "not a time" }, { due_at: "10000-01-01T00:00" }, { due_at: "-4714-01-01T00:00" },
          { due_at: "infinity" }, { due_at: "-infinity" }, { due_at: "2026-12-15T09:30", note: "a" * 301 } ].each do |attributes|
          expect { add(lead, assigned_to_id: user.id, **attributes) }.not_to change(FollowUp, :count)

          expect(response).to have_http_status(:unprocessable_content)
          expect(html.at("main h1").text).to eq("Jordan Lee")
          expect(html.at("[role=alert]").text.squish).to match(/Due (can't be blank|must be a real date and time)|Follow-up note is too long/)
          expect(html.at("#app-sidebar a[aria-current='page']").text.squish).to eq("Leads")
        end
        expect(html.at("input#follow_up_note")["aria-invalid"]).to eq("true")
      end

      it "says the due time is missing for an infinite one" do
        %w[ infinity -infinity ].each do |value|
          expect { add(lead, due_at: value, assigned_to_id: user.id) }.not_to change(FollowUp, :count)

          expect(response).to have_http_status(:unprocessable_content)
          expect(html.at("[role=alert]").text.squish).to include("Due can't be blank")
          expect(html.at("input#follow_up_due_at")["value"]).to be_nil
        end
      end

      it "refuses an archived lead and offers no form on its page" do
        lead.archive!(by: user)

        expect { add(lead, due_at: "2026-12-15T09:30", assigned_to_id: user.id) }.not_to change(FollowUp, :count)
        expect(response).to have_http_status(:unprocessable_content)
        expect(html.at("[role=alert]").text.squish).to include("Restore this lead before changing its follow-ups.")

        get admin_lead_path(lead)
        expect(html.at("form[action='#{admin_lead_follow_ups_path(lead)}']")).to be_nil
      end

      it "keeps the note out of the request log" do
        add(lead, due_at: "2026-12-15T09:30", note: "Private", assigned_to_id: user.id)

        expect(request.filtered_parameters.dig("follow_up", "note")).to eq("[FILTERED]")
      end

      it "answers 404 for a lead that does not exist" do
        add(SecureRandom.uuid, due_at: "2026-12-15T09:30", assigned_to_id: user.id)

        expect(response).to have_http_status(:not_found)
      end
    end
  end

  context "as staff who cannot manage leads" do
    before do
      sign_in_as(world.staff_sam)
      lead.update_columns(assigned_to_id: world.staff_sam.id)
    end

    it "adds follow-ups for themselves only, whoever the form names" do
      get admin_lead_path(lead)
      expect(html.at("select#follow_up_assigned_to_id")).to be_nil

      add(lead, due_at: "2026-12-15T09:30", assigned_to_id: world.admin.id)

      expect(response).to redirect_to(admin_lead_path(lead, anchor: "follow-ups"))
      expect(FollowUp.last).to have_attributes(lead: lead, assigned_to: world.staff_sam)
    end

    it "answers 404 for a lead not assigned to them" do
      expect { add(create(:lead), due_at: "2026-12-15T09:30") }.not_to change(FollowUp, :count)

      expect(response).to have_http_status(:not_found)
    end
  end

  it "shows open follow-ups soonest first with Overdue marked, then done ones, and an empty state when there are none" do
    travel_to Time.zone.local(2026, 12, 15, 10, 0)
    sign_in_as(world.admin)
    get admin_lead_path(lead)
    expect(html.at("section[aria-labelledby='follow-ups'] h3").text).to eq("No follow-ups yet")

    create(:follow_up, lead: lead, due_at: Time.zone.local(2026, 12, 16, 9, 0), note: "Later")
    create(:follow_up, lead: lead, due_at: Time.zone.local(2026, 12, 15, 9, 0), note: "<b>Overdue</b>")
    create(:follow_up, :done, lead: lead, completed_by: world.staff_leads, completed_at: Time.zone.local(2026, 12, 14, 16, 0),
                              note: "Sent the brochure")

    get admin_lead_path(lead)

    open = html.css("main ol[aria-label='Open follow-ups'] > li")
    expect(open.map { it.at("p").text }).to eq([ "<b>Overdue</b>", "Later" ])
    expect(open.map { it.css(".badge").map(&:text) }).to eq([ [ "Overdue" ], [] ])
    expect(open.first.at("button").text.squish).to eq("Mark done: <b>Overdue</b>")
    expect(html.at("main ol[aria-label='Done follow-ups'] > li").text.squish)
      .to include("Done by Lee Leads, 14 December 2026, 4:00 PM", "Sent the brochure")
  end

  it "refuses client users with 403 and adds nothing, even for a lead that does not exist" do
    sign_in_as(world.acme_owner)

    expect { add(lead, due_at: "2026-12-15T09:30") }.not_to change(FollowUp, :count)
    expect(response).to have_http_status(:forbidden)

    add(SecureRandom.uuid, due_at: "2026-12-15T09:30")
    expect(response).to have_http_status(:forbidden)
  end

  it "redirects signed-out visitors to sign in and adds nothing" do
    expect { add(lead, due_at: "2026-12-15T09:30") }.not_to change(FollowUp, :count)

    expect(response).to redirect_to(login_path)
  end
end
