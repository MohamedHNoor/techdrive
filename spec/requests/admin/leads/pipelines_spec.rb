require "rails_helper"

RSpec.describe "Admin lead pipeline", type: :request do
  def html = Nokogiri::HTML(response.body)
  def column(stage) = html.at("main section[data-kanban-stage='#{stage}']")
  def card_names(stage) = column(stage).css("li h3 a").map(&:text)

  [ :admin, :staff_leads ].each do |person|
    context "as #{person}" do
      before { sign_in_as(world.public_send(person)) }

      it "shows a column per stage, in order, each with its current leads newest first and a count" do
        create(:lead, contact_name: "Old New", created_at: 2.days.ago)
        create(:lead, contact_name: "Fresh New", created_at: 1.hour.ago)
        create(:lead, contact_name: "Qualified One", stage: "qualified")
        create(:lead, :lost, contact_name: "Lost One")
        create(:lead, contact_name: "Archived One").update_columns(archived_at: Time.current)

        get admin_leads_pipeline_path

        expect(response).to have_http_status(:ok)
        expect(html.at("main h1").text).to eq("Pipeline")
        expect(html.css("main section h2").map { it.text.squish }).to eq([
          "New 2 leads", "Contacted 0 leads", "Qualified 1 lead", "Proposal sent 0 leads", "Negotiation 0 leads", "Won 0 leads", "Lost 1 lead"
        ])
        expect(html.css("main section").map { it["aria-labelledby"] }).to eq(Lead::STAGES.map { "stage-#{it}" })
        expect(card_names("new")).to eq([ "Fresh New", "Old New" ])
        expect(card_names("qualified")).to eq([ "Qualified One" ])
        expect(card_names("lost")).to eq([ "Lost One" ])
        expect(column("contacted").text.squish).to include("No leads in this stage.")
        expect(column("contacted").at("ol")).to be_nil
        expect(html.at("main").text).not_to include("Archived One")
        expect(html.at("#app-sidebar a[aria-current='page']").text.squish).to eq("Leads")
      end

      it "gives each card its details and a stage form that returns to the pipeline" do
        travel_to(Time.zone.local(2026, 12, 7, 14, 30)) do
          create(:lead, contact_name: "Priya Patel", company_name: "Harbour Studio", stage: "negotiation",
                        service_choice: create(:service, name: "Business websites", status: "published").id)
        end
        lead = Lead.sole

        get admin_leads_pipeline_path

        card = column("negotiation").at("li")
        expect(card["draggable"]).to eq("true")
        expect(card.at("h3 a")["href"]).to eq(admin_lead_path(lead))
        expect(card.at("h3 a")["id"]).to eq("card_lead_#{lead.id}")
        expect(card.at("h3 a")["data-controller"]).to be_nil
        expect(card.css("div.grid p").map { it.text.squish })
          .to eq([ "Harbour Studio", "Business websites", "Unassigned", "Received 7 December 2026, 2:30 PM" ])

        lead.update!(assigned_to: world.staff_sam)
        get admin_leads_pipeline_path
        expect(column("negotiation").css("li div.grid p")[2].text.squish).to eq("Assigned to Sam Staff")
        form = card.at("form")
        expect(form["action"]).to eq(admin_lead_stage_path(lead))
        expect(form.at("input[name='_method']")["value"]).to eq("patch")
        expect(form.at("input[name='return_to']")["value"]).to eq("pipeline")
        select = form.at("select")
        expect([ select["id"], select["name"] ]).to eq([ "lead_#{lead.id}_lead_stage", "lead[stage]" ])
        expect(form.at("label[for='#{select["id"]}']").text.squish).to eq("Stage")
        expect(select.at("option[selected]")["value"]).to eq("negotiation")
        expect(form.at("button[type=submit]").text.squish).to eq("Move Priya Patel")
      end

      it "keeps a converted lead's card in Won, with no stage form and no dragging" do
        create(:lead, :won, contact_name: "Still Won")
        converted = create(:lead, :converted, contact_name: "Aroha Ngata")

        get admin_leads_pipeline_path

        expect(card_names("won")).to contain_exactly("Still Won", "Aroha Ngata")
        card = column("won").css("li").find { it.at("h3 a").text == "Aroha Ngata" }
        expect(card.attributes.keys).not_to include("draggable", "data-kanban-target", "data-action")
        expect(card["class"]).not_to include("cursor-grab")
        expect(card.at("form, select, button")).to be_nil
        expect(card.css("p").last.text.squish).to eq("Converted to a client")
        expect(card.at("h3 a")["href"]).to eq(admin_lead_path(converted))
        expect(column("won").css("li[draggable='true'] h3 a").map(&:text)).to eq([ "Still Won" ])
      end

      it "brings the moved card into view and focus, and only that card" do
        moved = create(:lead, contact_name: "Moved Lead")
        create(:lead, contact_name: "Other Lead")

        patch admin_lead_stage_path(moved), params: { lead: { stage: "contacted" }, return_to: "pipeline" }
        follow_redirect!

        expect(html.css("main [data-controller='scroll-into-view']").map(&:text)).to eq([ "Moved Lead" ])
        expect(card_names("contacted")).to eq([ "Moved Lead" ])

        get admin_leads_pipeline_path
        expect(html.css("main [data-controller='scroll-into-view']")).to be_empty
      end

      it "shows an empty state with no current leads" do
        create(:lead).update_columns(archived_at: Time.current)

        get admin_leads_pipeline_path

        expect(html.at("main h2").text).to eq("No leads in the pipeline")
        expect(html.at("main").text.squish).to include("New enquiries from the contact form start in New. Archived leads are under Archived.")
        expect(html.css("main section")).to be_empty
      end

      it "shows HTML in a lead as text" do
        create(:lead, contact_name: "<script>alert(1)</script>", company_name: "<b>Co</b>")

        get admin_leads_pipeline_path

        expect(response.body).not_to include("<script>alert(1)</script>", "<b>Co</b>")
        expect(card_names("new")).to eq([ "<script>alert(1)</script>" ])
        expect(html.css("main b")).to be_empty
      end

      it "runs the same number of queries however many leads, and people they are assigned to, it shows" do
        # Not the signed-in user: their row is already in the query cache, which would hide the preload.
        create(:lead, assigned_to: create(:user, :staff))
        count_queries = lambda do
          queries = 0
          counter = ->(*, payload) { queries += 1 unless payload[:name].in?(%w[ SCHEMA TRANSACTION ]) || payload[:cached] }
          ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get admin_leads_pipeline_path }
          queries
        end

        baseline = count_queries.call
        create(:lead, stage: "contacted")
        create(:lead, stage: "won", service_choice: create(:service, status: "published").id)
        create(:lead, :lost)
        create(:lead, source: "referral", company_name: nil, assigned_to: create(:user, :staff))

        expect(count_queries.call).to eq(baseline)
        expect(html.css("main section li").size).to eq(5)
      end
    end
  end

  it "is not read as a lead's page" do
    sign_in_as(world.admin)

    get "/admin/leads/pipeline"

    expect(response).to have_http_status(:ok)
    expect(html.at("main h1").text).to eq("Pipeline")
  end

  describe "staff who cannot manage leads" do
    before { sign_in_as(world.staff_sam) }

    it "see only the current leads assigned to them" do
      create(:lead, contact_name: "Sam's Lead", stage: "qualified", assigned_to: world.staff_sam)
      create(:lead, contact_name: "Sam's Archived", assigned_to: world.staff_sam, archived_at: 1.day.ago)
      create(:lead, contact_name: "Alex's Lead", assigned_to: world.staff_alex)
      create(:lead, contact_name: "Nobody's Lead")

      get admin_leads_pipeline_path

      expect(response).to have_http_status(:ok)
      expect(Lead::STAGES.flat_map { card_names(it) }).to eq([ "Sam's Lead" ])
      expect(card_names("qualified")).to eq([ "Sam's Lead" ])
    end

    it "are told when no lead is assigned to them" do
      create(:lead)

      get admin_leads_pipeline_path

      expect(html.at("main h2").text).to eq("No leads assigned to you")
      expect(html.at("main").text).to include("Leads appear here when someone assigns them to you.")
    end
  end

  describe "refusals" do
    it "refuses client users with 403" do
      sign_in_as(world.acme_owner)

      get admin_leads_pipeline_path

      expect(response).to have_http_status(:forbidden)
    end

    it "redirects signed-out visitors to sign in" do
      get admin_leads_pipeline_path

      expect(response).to redirect_to(login_path)
    end
  end
end
