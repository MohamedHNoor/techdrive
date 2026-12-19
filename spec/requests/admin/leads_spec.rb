require "rails_helper"

RSpec.describe "Admin leads", type: :request do
  def html = Nokogiri::HTML(response.body)
  def fields = html.css("main dl > div").to_h { [ it.at("dt").text, it.at("dd") ] }

  let(:service) { create(:service, name: "Business websites", status: "published") }

  describe "the lead list" do
    def sidebar_labels = html.css("#app-sidebar a").map { it.text.squish }
    def rows = html.css("main table tbody tr")
    def names = rows.map { it.at("th a").text }
    def summary = html.at("main p:contains('Showing')")&.text&.squish
    def pages = html.at("main nav[aria-label='Lead pages']")
    def page_link(text) = pages.at("a:contains('#{text}')")

    [ :admin, :staff_leads ].each do |person|
      context "as #{person}" do
        before { sign_in_as(world.public_send(person)) }

        it "lists every lead newest first, with stage, assignee, source, company, service and received time" do
          travel_to(Time.zone.local(2026, 12, 6, 9, 15)) do
            create(:lead, contact_name: "Older Lead", source: "referral", stage: "qualified", company_name: nil)
          end
          travel_to(Time.zone.local(2026, 12, 7, 14, 30)) do
            create(:lead, contact_name: "Newer Lead", company_name: "Harbour & Co.", service_choice: service.id,
                          assigned_to: world.staff_sam)
          end

          get admin_leads_path

          expect(response).to have_http_status(:ok)
          expect(html.at("main h1").text).to eq("Leads")
          expect(html.at("main table caption").text).to eq("Leads")
          expect(html.css("main table thead th").map(&:text)).to eq([ "Name", "Stage", "Assigned to", "Source", "Company", "Service", "Received" ])
          expect(names).to eq([ "Newer Lead", "Older Lead" ])
          expect(rows.first.at("th a")["href"]).to eq(admin_lead_path(Lead.find_by!(contact_name: "Newer Lead")))
          expect(rows.first.css("td").map { it.text.squish })
            .to eq([ "New", "Sam Staff", "Website", "Harbour & Co.", "Business websites", "7 December 2026, 2:30 PM" ])
          expect(rows.first.at("time")["datetime"]).to eq("2026-12-07T14:30:00+13:00")
          expect(rows.last.css("td").map { it.text.squish }.first(4)).to eq([ "Qualified", "Unassigned", "Referral", "Not given" ])
          expect(summary).to eq("Showing 1–2 of 2 leads")
          expect(pages).to be_nil
          expect(html.at("main a:contains('Clear filters')")).to be_nil
          expect(sidebar_labels).to include("Leads")
          expect(html.at("#app-sidebar a[aria-current='page']").text.squish).to eq("Leads")
        end

        it "searches name, email and company, matching % literally" do
          create(:lead, contact_name: "Priya Patel", email: "one@example.test")
          create(:lead, contact_name: "Sam Smith", email: "priya@example.test")
          create(:lead, contact_name: "Lee Wong", company_name: "Priya Studio")
          create(:lead, contact_name: "Pure Co", company_name: "100% Pure")
          create(:lead, contact_name: "Nobody", email: "nobody@example.test", company_name: "Elsewhere")

          get admin_leads_path(q: "  PRIYA ")
          expect(names).to contain_exactly("Priya Patel", "Sam Smith", "Lee Wong")
          expect(html.at("input#q")["value"]).to eq("PRIYA")
          expect(html.at("main a:contains('Clear filters')")["href"]).to eq(admin_leads_path)

          get admin_leads_path(q: "0%")
          expect(names).to eq([ "Pure Co" ])
        end

        it "uses only the first 100 characters of a search" do
          create(:lead, contact_name: "a" * 100)

          get admin_leads_path(q: "a" * 100 + "zzz")

          expect(names).to eq([ "a" * 100 ])
          expect(html.at("input#q")["value"]).to eq("a" * 100)
        end

        it "filters by stage, by source and by received date, alone and combined" do
          travel_to(Time.zone.local(2026, 12, 5, 10)) { create(:lead, contact_name: "Dec 5 website") }
          travel_to(Time.zone.local(2026, 12, 6, 0, 0)) { create(:lead, contact_name: "Dec 6 referral", source: "referral", stage: "won") }
          travel_to(Time.zone.local(2026, 12, 7, 23, 59, 59)) { create(:lead, contact_name: "Dec 7 won", stage: "won") }
          travel_to(Time.zone.local(2026, 12, 8, 0, 0)) { create(:lead, contact_name: "Dec 8 website") }

          get admin_leads_path(stage: "won")
          expect(names).to eq([ "Dec 7 won", "Dec 6 referral" ])
          expect(html.at("select#stage option[selected]").text).to eq("Won")

          get admin_leads_path(source: "referral")
          expect(names).to eq([ "Dec 6 referral" ])
          expect(html.at("select#source option[selected]").text).to eq("Referral")

          get admin_leads_path(from: "2026-12-06")
          expect(names).to eq([ "Dec 8 website", "Dec 7 won", "Dec 6 referral" ])

          get admin_leads_path(to: "2026-12-07")
          expect(names).to eq([ "Dec 7 won", "Dec 6 referral", "Dec 5 website" ])

          get admin_leads_path(from: "2026-12-06", to: "2026-12-07", stage: "won", source: "website")
          expect(names).to eq([ "Dec 7 won" ])
          expect([ html.at("input#from")["value"], html.at("input#to")["value"] ]).to eq([ "2026-12-06", "2026-12-07" ])
        end

        it "ignores filter values that don't fit, never failing" do
          create(:lead, contact_name: "Only Lead")

          [ { stage: "archived" }, { source: "advert" }, { from: "07/12/2026" }, { to: "2026-13-45" }, { q: "   " },
            { "stage[]" => "won" }, { "q[x]" => "y" }, { from: "300000-01-01" }, { to: "-5000-01-01" },
            { from: "1" * 200 }, { from: "20261207" }, { q: "\u0000" } ].each do |query|
            get admin_leads_path(query)

            expect(response).to have_http_status(:ok), query.inspect
            expect(names).to eq([ "Only Lead" ]), query.inspect
            expect(html.at("main a:contains('Clear filters')")).to be_nil, query.inspect
          end
          expect(html.at("select#stage option[selected]")).to be_nil
        end

        it "keeps the search term out of the request log, but not the other filters" do
          get admin_leads_path(q: "Priya Patel", stage: "won")

          expect(request.filtered_parameters).to include("q" => "[FILTERED]", "stage" => "won")
          expect(request.filtered_path).to include("q=[FILTERED]", "stage=won")
          expect(request.filtered_path).not_to include("Priya")
        end

        it "searches past NUL characters and accepts the edge years of YYYY-MM-DD" do
          create(:lead, contact_name: "Priya Patel")
          create(:lead, contact_name: "Sam Smith")

          get admin_leads_path(q: "Pri\u0000ya")
          expect(response).to have_http_status(:ok)
          expect(names).to eq([ "Priya Patel" ])

          [ { from: "0001-01-01" }, { to: "9999-12-31" } ].each do |query|
            get admin_leads_path(query)

            expect(response).to have_http_status(:ok), query.inspect
            expect(names).to contain_exactly("Priya Patel", "Sam Smith"), query.inspect
          end
        end

        it "filters by assignee, with Unassigned and the people leads can be assigned to" do
          deactivated = create(:user, :staff, name: "Dee Gone")
          create(:lead, contact_name: "Sam's Lead", assigned_to: world.staff_sam, stage: "won")
          create(:lead, contact_name: "Sam's Other", assigned_to: world.staff_sam)
          create(:lead, contact_name: "Dee's Lead", assigned_to: deactivated)
          create(:lead, contact_name: "Nobody's Lead")
          deactivated.update!(deactivated_at: Time.current)

          get admin_leads_path
          options = html.css("main select#assignee option").map { [ it.text, it["value"] ] }
          expect(html.at("label[for='assignee']").text.squish).to eq("Assigned to")
          expect(options).to eq([ [ "Anyone", "" ], [ "Unassigned", "none" ], *User.assignable.pluck(:name, :id) ])
          expect(options.map(&:first)).to include("Sam Staff")
          expect(options.map(&:first)).not_to include("Dee Gone")
          expect(html.css("main select#assignee option[selected]")).to be_empty

          get admin_leads_path(assignee: world.staff_sam.id)
          expect(names).to eq([ "Sam's Other", "Sam's Lead" ])
          expect(html.at("main select#assignee option[selected]").text).to eq("Sam Staff")
          expect(html.at("main a:contains('Clear filters')")["href"]).to eq(admin_leads_path)

          get admin_leads_path(assignee: "none")
          expect(names).to eq([ "Nobody's Lead" ])
          expect(html.at("main select#assignee option[selected]").text).to eq("Unassigned")

          get admin_leads_path(assignee: world.staff_sam.id, stage: "won")
          expect(names).to eq([ "Sam's Lead" ])
        end

        it "ignores an assignee that isn't in the list" do
          deactivated = create(:user, :staff, :deactivated)
          create(:lead, assigned_to: world.staff_sam)
          create(:lead)

          [ deactivated.id, world.acme_owner.id, SecureRandom.uuid, "not-an-id", "NONE", "", [ "none" ] ].each do |assignee|
            get admin_leads_path(assignee: assignee)

            expect(response).to have_http_status(:ok)
            expect(rows.size).to eq(2), assignee.inspect
            expect(html.at("main a:contains('Clear filters')")).to be_nil
          end
        end

        it "runs the same number of queries however many people the leads are assigned to" do
          # Not the signed-in user: their row is already in the query cache, which would hide the preload.
          create(:lead, assigned_to: create(:user, :staff))
          count_queries = lambda do
            queries = 0
            counter = ->(*, payload) { queries += 1 unless payload[:name].in?(%w[ SCHEMA TRANSACTION ]) || payload[:cached] }
            ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get admin_leads_path }
            queries
          end

          baseline = count_queries.call
          create(:lead, assigned_to: create(:user, :staff))
          create(:lead, assigned_to: create(:user, :staff))
          create(:lead)

          expect(count_queries.call).to eq(baseline)
          expect(rows.size).to eq(4)
        end

        context "with more than one page" do
          before do
            26.times { |n| create(:lead, contact_name: format("Lead %02d", n + 1), created_at: (26 - n).minutes.ago, stage: "won") }
            create(:lead, contact_name: "Not won", created_at: 1.minute.ago)
          end

          it "shows 25 leads a page, with Previous and Next links that keep the filters" do
            get admin_leads_path(stage: "won")

            expect(rows.size).to eq(25)
            expect(names.first).to eq("Lead 26")
            expect(summary).to eq("Showing 1–25 of 26 leads")
            expect(pages.text.squish).to eq("Previous Page 1 of 2 Next")
            expect(pages.at("span[aria-disabled='true']").text).to eq("Previous")
            expect(page_link("Next")["rel"]).to eq("next")

            get page_link("Next")["href"]

            expect(request.query_parameters).to eq("stage" => "won", "page" => "2")
            expect(names).to eq([ "Lead 01" ])
            expect(summary).to eq("Showing 26–26 of 26 leads")
            expect(pages.text.squish).to eq("Previous Page 2 of 2 Next")
            expect(pages.at("span[aria-disabled='true']").text).to eq("Next")
            expect(page_link("Previous")["rel"]).to eq("prev")

            get page_link("Previous")["href"]
            expect(request.query_parameters["stage"]).to eq("won")
            expect(names.first).to eq("Lead 26")
          end

          it "redirects a page past the end to the last page, keeping the filters" do
            get admin_leads_path(stage: "won", q: "Lead", page: "999")

            expect(response).to redirect_to(admin_leads_path(q: "Lead", stage: "won", page: 2))
          end

          it "keeps the assignee through the pages and the past-the-end redirect" do
            Lead.where(stage: "won").update_all(assigned_to_id: world.staff_sam.id)

            get admin_leads_path(assignee: world.staff_sam.id)
            expect(summary).to eq("Showing 1–25 of 26 leads")
            expect(Rack::Utils.parse_query(URI(page_link("Next")["href"]).query)).to eq("assignee" => world.staff_sam.id, "page" => "2")

            get admin_leads_path(assignee: world.staff_sam.id, page: 9)
            expect(response).to redirect_to(admin_leads_path(assignee: world.staff_sam.id, page: 2))

            get admin_leads_path(assignee: "none")
            expect(names).to eq([ "Not won" ])
          end

          it "treats a malformed page as page 1" do
            [ "0", "-1", "abc", "1.5", "9999999" ].each do |page|
              get admin_leads_path(page: page)

              expect(response).to have_http_status(:ok), page
              expect(names.first).to eq("Not won"), page
            end

            get "#{admin_leads_path}?page[]=2"
            expect(response).to have_http_status(:ok)
            expect(names.first).to eq("Not won")
          end
        end

        it "shows an empty state with no leads, and another when the filters match none" do
          get admin_leads_path

          expect(html.at("main h2").text).to eq("No current leads")
          expect(html.at("main").text).to include("Archived leads are under Archived.")
          expect(html.css("main table")).to be_empty
          expect(summary).to be_nil

          create(:lead)
          get admin_leads_path(stage: "lost")

          expect(html.at("main h2").text).to eq("No leads match these filters")
          expect(html.css("main a:contains('Clear filters')").map { it["href"] }).to all(eq(admin_leads_path))
        end

        it "shows HTML in a lead as text" do
          create(:lead, contact_name: "<b>Bold</b> Name", company_name: "<i>Co</i>")

          get admin_leads_path

          expect(response.body).not_to include("<b>Bold</b>", "<i>Co</i>")
          expect(names).to eq([ "<b>Bold</b> Name" ])
        end
      end
    end

    describe "the archived list and the view tabs" do
      def tabs = html.css("main nav[aria-label='Lead views'] a").map { [ it.text, it["href"], it["aria-current"] ] }
      def archive(lead) = lead.tap { it.update_columns(archived_at: Time.current) }

      before { sign_in_as(world.staff_leads) }

      it "keeps archived leads off the list and shows only them under Archived" do
        create(:lead, contact_name: "Current Lead")
        archive(create(:lead, contact_name: "Archived Lead"))

        get admin_leads_path
        expect(names).to eq([ "Current Lead" ])
        expect(tabs).to eq([ [ "List", admin_leads_path, "page" ], [ "Pipeline", admin_leads_pipeline_path, nil ],
                             [ "Archived", admin_leads_path(status: "archived"), nil ] ])
        expect(html.at("main p").text.squish).to eq("Every current lead, whatever its source, newest first.")
        expect(html.at("main form input[name='status']")).to be_nil

        get admin_leads_path(status: "archived")
        expect(names).to eq([ "Archived Lead" ])
        expect(html.at("title").text).to eq("Archived leads · TechDrive")
        expect(html.at("main h1").text).to eq("Archived leads")
        expect(html.at("main table caption").text).to eq("Archived leads")
        expect(html.at("main p").text.squish).to eq("Archived leads, newest first. Open one to restore it.")
        expect(tabs.map(&:last)).to eq([ nil, nil, "page" ])
        expect(html.css("main form input[name='status']").map { it["value"] }).to eq([ "archived" ])
        expect(html.at("#app-sidebar a[aria-current='page']").text.squish).to eq("Leads")

        get admin_leads_pipeline_path
        expect(tabs.map(&:last)).to eq([ nil, "page", nil ])
      end

      it "says there are no current leads, not no leads, when every lead is archived" do
        archive(create(:lead, contact_name: "Archived Lead"))

        get admin_leads_path

        expect(html.css("main table")).to be_empty
        expect(html.at("main h2").text).to eq("No current leads")
        expect(html.at("main").text.squish).to include("Archived leads are under Archived.")
        expect(html.at("main").text).not_to include("No leads yet")
      end

      it "combines the filters with the archived list, keeping it through Clear filters" do
        archive(create(:lead, contact_name: "Priya Patel", stage: "won"))
        archive(create(:lead, contact_name: "Sam Smith", stage: "won"))
        create(:lead, contact_name: "Priya Current", stage: "won")

        get admin_leads_path(status: "archived", q: "priya", stage: "won")

        expect(names).to eq([ "Priya Patel" ])
        expect(html.at("main a:contains('Clear filters')")["href"]).to eq(admin_leads_path(status: "archived"))
      end

      it "filters the archived list by assignee, keeping both through Clear filters" do
        archive(create(:lead, contact_name: "Sam's Archived", assigned_to: world.staff_sam))
        archive(create(:lead, contact_name: "Nobody's Archived"))
        create(:lead, contact_name: "Sam's Current", assigned_to: world.staff_sam)

        get admin_leads_path(status: "archived", assignee: world.staff_sam.id)
        expect(names).to eq([ "Sam's Archived" ])
        expect(rows.first.css("td")[1].text.squish).to eq("Sam Staff")
        expect(html.at("main a:contains('Clear filters')")["href"]).to eq(admin_leads_path(status: "archived"))

        get admin_leads_path(status: "archived", assignee: "none")
        expect(names).to eq([ "Nobody's Archived" ])
      end

      it "keeps the archived list through the pages and the past-the-end redirect" do
        26.times { |n| archive(create(:lead, contact_name: "Archived #{n}", created_at: n.minutes.ago)) }

        get admin_leads_path(status: "archived")
        expect(summary).to eq("Showing 1–25 of 26 leads")
        expect(Rack::Utils.parse_query(URI(page_link("Next")["href"]).query)).to eq("status" => "archived", "page" => "2")

        get admin_leads_path(status: "archived", page: 9)
        expect(response).to redirect_to(admin_leads_path(status: "archived", page: 2))
      end

      it "ignores any other status" do
        create(:lead, contact_name: "Current Lead")
        archive(create(:lead, contact_name: "Archived Lead"))

        [ { status: "lost" }, { status: "ARCHIVED" }, { status: [ "archived" ] } ].each do |params|
          get admin_leads_path(params)

          expect(names).to eq([ "Current Lead" ])
          expect(html.at("main h1").text).to eq("Leads")
        end
      end

      it "has its own empty states" do
        get admin_leads_path(status: "archived")
        expect(html.at("main h2").text).to eq("No archived leads")
        expect(html.at("main").text.squish).to include("Leads you archive appear here, and can be restored from their page.")

        archive(create(:lead, contact_name: "Archived Lead"))
        get admin_leads_path(status: "archived", q: "nobody")
        expect(html.at("main h2").text).to eq("No archived leads match these filters")
        expect(html.at("main a.btn:contains('Clear filters')")["href"]).to eq(admin_leads_path(status: "archived"))
      end
    end

    it "shows staff who cannot manage leads only their assigned leads, current and archived" do
      create(:lead, contact_name: "Sam's Lead", assigned_to: world.staff_sam)
      create(:lead, contact_name: "Sam's Archived", assigned_to: world.staff_sam, archived_at: 1.day.ago)
      create(:lead, contact_name: "Alex's Lead", assigned_to: world.staff_alex)
      create(:lead, contact_name: "Nobody's Lead")
      sign_in_as(world.staff_sam)

      get admin_leads_path
      expect(response).to have_http_status(:ok)
      expect(names).to eq([ "Sam's Lead" ])
      expect(html.at("main h1 + p").text.squish).to eq("The current leads assigned to you, newest first.")
      expect(rows.first.css("td")[1].text.squish).to eq("Sam Staff")
      expect(sidebar_labels).to include("Leads")
      expect(html.css("main select#assignee, label[for='assignee']")).to be_empty

      [ "none", world.staff_alex.id ].each do |assignee|
        get admin_leads_path(assignee: assignee)
        expect(names).to eq([ "Sam's Lead" ])
        expect(html.at("main a:contains('Clear filters')")).to be_nil
      end

      get admin_leads_path(status: "archived")
      expect(names).to eq([ "Sam's Archived" ])
    end

    it "tells staff who cannot manage leads when none is assigned to them" do
      create(:lead)
      sign_in_as(world.staff_sam)

      get admin_leads_path

      expect(html.at("main h2").text).to eq("No leads assigned to you")
      expect(html.at("main").text).to include("Leads appear here when someone assigns them to you.")
    end
  end

  describe "a lead's detail page" do
    [ :admin, :staff_leads ].each do |person|
      context "as #{person}" do
        before { sign_in_as(world.public_send(person)) }

        it "shows the contact and enquiry fields, with a link to the website enquiry's consent record" do
          lead = travel_to(Time.zone.local(2026, 12, 7, 14, 30)) do
            create(:lead, contact_name: "Jordan Lee", email: "jordan@example.test", company_name: "Harbour & Co.",
                          country: "GB", service_choice: service.id, timeline: "3_6_months",
                          description: "Line one\nLine two")
          end

          get admin_lead_path(lead)

          expect(response).to have_http_status(:ok)
          expect(html.at("main h1").text).to eq("Jordan Lee")
          expect(html.css("main nav[aria-label] a").map(&:text)).to include("Leads")
          expect(html.at("main .badge").text).to eq("New")
          expect(html.at("main").text.squish).to include("Stage: New Unassigned Source: Website", "Received 7 December 2026, 2:30 PM")
          expect(html.at("main time")["datetime"]).to eq("2026-12-07T14:30:00+13:00")
          expect(fields.transform_values { it.text.squish }).to eq(
            "Email" => "jordan@example.test", "Company" => "Harbour & Co.", "Country" => "United Kingdom",
            "Service" => "Business websites", "Timeline" => "In 3 to 6 months", "Project description" => "Line one Line two")
          expect(fields["Email"].at("a")["href"]).to eq("mailto:jordan@example.test")
          expect(fields["Project description"].text).to eq("Line one\nLine two")
          expect(fields["Project description"]["class"]).to include("whitespace-pre-line")
          expect(html.at("main a:contains('View enquiry and consent record')")["href"]).to eq(admin_enquiry_path(lead))
          expect(html.at("#app-sidebar a[aria-current='page']").text.squish).to eq("Leads")
        end

        it "says 'Not given' for missing answers and links no enquiry for a lead from another source" do
          lead = create(:lead, source: "referral", company_name: nil, timeline: nil, stage: "proposal_sent")
          lead.update_columns(service_label: nil)

          get admin_lead_path(lead)

          expect(fields.transform_values { it.text.squish }).to include(
            "Company" => "Not given", "Service" => "Not given", "Timeline" => "Not given")
          expect(html.at("main").text.squish).to include("Stage: Proposal sent", "Source: Referral")
          expect(html.at("main").text).not_to include("View enquiry and consent record")
        end

        it "shows HTML in a lead as text" do
          lead = create(:lead, contact_name: "<b>Bold</b> Name", company_name: "<i>Co</i>",
                               description: "<script>alert(1)</script>\n<a href='https://evil.example'>link</a>")

          get admin_lead_path(lead)

          expect(response.body).not_to include("<b>Bold</b>", "<i>Co</i>", "<script>alert(1)</script>")
          expect(html.css("main script, main b, main i")).to be_empty
          expect(html.css("main a[href='https://evil.example']")).to be_empty
          expect(html.at("main h1").text).to eq("<b>Bold</b> Name")
        end

        it "shows an issued proposal on the timeline, after which the lead is at Proposal sent" do
          lead = create(:lead, stage: "contacted")
          proposal = create(:proposal, lead:, title: "Clinic booking system", expires_on: Date.current + 30, items: [ {} ])
          Crm::ProposalIssuance.new(proposal, actor: world.admin).call

          get admin_lead_path(lead)

          entries = html.css("main ol[aria-label='Activity'] > li").map { it.text.squish }
          issued = entries.index { it.start_with?("Issued proposal #{proposal.reload.number} Avery Admin") }
          moved = entries.index { it.start_with?("Moved from Contacted to Proposal sent Avery Admin") }
          expect(entries[issued]).to end_with("Clinic booking system")
          expect(moved).to be < issued
          expect(html.at("main").text.squish).to include("Stage: Proposal sent")
        end

        it "shows the activity timeline newest first, naming who added each entry" do
          lead = create(:lead)
          travel_to(Time.zone.local(2026, 12, 7, 9, 0)) do
            create(:lead_activity, lead: lead, actor: world.staff_leads, body: "First call.\nNo answer.")
          end
          travel_to(Time.zone.local(2026, 12, 8, 16, 45)) do
            create(:lead_activity, lead: lead, actor: world.admin, body: "Sent the brochure.")
          end
          create(:lead_activity, lead: lead, actor: nil, kind: "system", body: nil, occurred_at: Time.zone.local(2026, 12, 6, 8, 0))
          create(:lead_activity, lead: create(:lead), body: "Another lead's note.")

          get admin_lead_path(lead)

          entries = html.css("main ol[aria-label='Activity'] > li")
          expect(entries.map { it.text.squish }).to eq([
            "Note Avery Admin 8 December 2026, 4:45 PM Sent the brochure.",
            "Note Lee Leads 7 December 2026, 9:00 AM First call. No answer.",
            "System System 6 December 2026, 8:00 AM"
          ])
          expect(entries.first.at("time")["datetime"]).to eq("2026-12-08T16:45:00+13:00")
          expect(entries[1].at("p").text).to eq("First call.\nNo answer.")
          expect(entries[1].at("p")["class"]).to include("whitespace-pre-line")
          expect(html.at("main h2#activity").text).to eq("Activity")
          expect(html.at("main h2#activity")["tabindex"]).to eq("-1")
          expect(html.at("main h2#activity")["data-controller"]).to be_nil
          expect(html.at("main form textarea#lead_activity_body")).to be_present
          expect(html.at("main textarea#lead_activity_body").ancestors("form").first["action"]).to eq(admin_lead_activities_path(lead))
          expect(html.at("label[for='lead_activity_body']").text.squish).to eq("Note")
        end

        it "runs the same number of queries however many people added to the timeline" do
          lead = create(:lead)
          # Not the signed-in user: their row is already in the query cache, which would hide the preload.
          create(:lead_activity, lead: lead, actor: create(:user, :staff))
          count_queries = lambda do
            queries = 0
            counter = ->(*, payload) { queries += 1 unless payload[:name].in?(%w[ SCHEMA TRANSACTION ]) || payload[:cached] }
            ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get admin_lead_path(lead) }
            queries
          end

          baseline = count_queries.call
          create(:lead_activity, lead: lead, actor: world.admin)
          create(:lead_activity, lead: lead, actor: world.staff_leads)
          create(:lead_activity, lead: lead, actor: nil, kind: "system", body: nil)

          expect(count_queries.call).to eq(baseline)
          expect(html.css("main ol[aria-label='Activity'] > li").size).to eq(4)
        end

        it "shows a note's HTML as text" do
          lead = create(:lead)
          create(:lead_activity, lead: lead, body: "<script>alert(1)</script> <b>bold</b>")

          get admin_lead_path(lead)

          expect(response.body).not_to include("<script>alert(1)</script>", "<b>bold</b>")
          expect(html.at("main ol[aria-label='Activity'] p").text).to eq("<script>alert(1)</script> <b>bold</b>")
        end

        it "shows an empty state with no activity" do
          get admin_lead_path(create(:lead))

          expect(html.css("main ol[aria-label='Activity']")).to be_empty
          expect(html.at("section[aria-labelledby=activity] h3").text).to eq("No activity yet")
          expect(html.at("section[aria-labelledby=activity] h3").parent.text.squish).to include("Notes, stage changes and assignments appear here, newest first.")
        end

        it "offers no note form to someone who cannot add notes" do
          lead = create(:lead)
          allow_any_instance_of(Admin::LeadActivityPolicy).to receive(:create?).and_return(false)

          get admin_lead_path(lead)

          expect(html.css("main form[action='#{admin_lead_activities_path(lead)}'], main textarea")).to be_empty
          expect(html.at("main h2#activity")).to be_present
        end

        it "offers a stage form and an Archive button for a current lead" do
          lead = create(:lead, contact_name: "Priya Patel", stage: "qualified")

          get admin_lead_path(lead)

          form = html.at("main form[action='#{admin_lead_stage_path(lead)}']")
          expect(form.at("input[name='_method']")["value"]).to eq("patch")
          expect(html.at("label[for='lead_stage']").text.squish).to eq("Stage")
          expect(form.css("select#lead_stage option").map { [ it.text, it["value"] ] })
            .to eq(Lead::STAGES.map { [ it.humanize, it ] })
          expect(form.at("select#lead_stage option[selected]")["value"]).to eq("qualified")
          expect(form.at("button[type=submit]").text.squish).to eq("Change stage")
          archive = html.at("main form[action='#{admin_lead_archive_path(lead)}']")
          expect(archive.at("button").text.squish).to eq("Archive")
          expect(archive["data-turbo-confirm"]).to eq(
            "Archive Priya Patel? The lead leaves the pipeline and the lead list. You can restore it from Archived leads.")
          expect(archive.at("input[name='_method']")).to be_nil
          expect(html.at("main").text).not_to include("Restore", "Lost reason")
        end

        it "offers an assignment form for a current lead, with its assignee chosen" do
          lead = create(:lead, assigned_to: world.staff_sam)
          deactivated = create(:user, :staff, :deactivated)
          [ world.admin, world.staff_leads ]

          get admin_lead_path(lead)

          expect(html.at("main").text.squish).to include("Stage: New Assigned to Sam Staff Source: Website")
          form = html.at("main form[action='#{admin_lead_assignment_path(lead)}']")
          expect(form.at("input[name='_method']")["value"]).to eq("patch")
          expect(html.at("label[for='lead_assigned_to_id']").text.squish).to eq("Assigned to")
          options = form.css("select#lead_assigned_to_id option").map { [ it.text, it["value"] ] }
          expect(options).to eq([ [ "Unassigned", "" ], *User.assignable.pluck(:name, :id) ])
          expect(options.map(&:first)).to include("Avery Admin", "Lee Leads", "Sam Staff")
          expect(options.map(&:last)).not_to include(deactivated.id, world.acme_owner.id)
          expect(form.at("select#lead_assigned_to_id option[selected]").text).to eq("Sam Staff")
          expect(form.at("button[type=submit]").text.squish).to eq("Assign")
        end

        it "keeps an assignee deactivated since in the list, chosen and marked no longer active" do
          gone = create(:user, :staff, name: "Dee Gone")
          lead = create(:lead, assigned_to: gone)
          gone.update!(deactivated_at: Time.current)
          [ world.admin, world.staff_leads ]

          get admin_lead_path(lead)

          expect(html.at("main").text.squish).to include("Assigned to Dee Gone")
          options = html.css("main select#lead_assigned_to_id option").map { [ it.text, it["value"] ] }
          expect(options).to eq([ [ "Unassigned", "" ], [ "Dee Gone (no longer active)", gone.id ], *User.assignable.pluck(:name, :id) ])
          expect(html.at("main select#lead_assigned_to_id option[selected]").text).to eq("Dee Gone (no longer active)")
        end

        it "chooses Unassigned for an unassigned lead" do
          get admin_lead_path(create(:lead))

          expect(html.at("main select#lead_assigned_to_id option").text).to eq("Unassigned")
          expect(html.css("main select#lead_assigned_to_id option[selected]")).to be_empty
        end

        it "shows assignments on the timeline" do
          lead = create(:lead)
          travel_to(Time.zone.local(2026, 12, 9, 9, 0)) { lead.assign(world.staff_sam, by: world.staff_leads) }
          travel_to(Time.zone.local(2026, 12, 9, 10, 0)) { lead.assign(world.staff_alex, by: world.admin) }
          travel_to(Time.zone.local(2026, 12, 9, 11, 0)) { lead.assign(nil, by: world.admin) }

          get admin_lead_path(lead)

          expect(html.css("main ol[aria-label='Activity'] > li").map { it.text.squish }).to eq([
            "Unassigned from Alex Staff Avery Admin 9 December 2026, 11:00 AM",
            "Reassigned from Sam Staff to Alex Staff Avery Admin 9 December 2026, 10:00 AM",
            "Assigned to Sam Staff Lee Leads 9 December 2026, 9:00 AM"
          ])
          expect(html.at("main").text.squish).to include("Stage: New Unassigned Source: Website")
        end

        it "shows a lost lead's reason" do
          lead = create(:lead, :lost, lost_reason: "<b>Chose</b> another agency")

          get admin_lead_path(lead)

          expect(html.at("main").text.squish).to include("Stage: Lost", "Lost reason: <b>Chose</b> another agency")
          expect(html.css("main b")).to be_empty
        end

        it "shows an archived lead with the date and a Restore button, and no stage form" do
          lead = create(:lead)
          travel_to(Time.zone.local(2026, 12, 9, 10, 5)) { lead.archive!(by: world.admin) }

          get admin_lead_path(lead)

          expect(html.at("main").text.squish).to include("Archived Archived 9 December 2026, 10:05 AM")
          expect(html.at("main form[action='#{admin_lead_stage_path(lead)}']")).to be_nil
          expect(html.at("main form[action='#{admin_lead_assignment_path(lead)}'], main select")).to be_nil
          restore = html.at("main form[action='#{admin_lead_archive_path(lead)}']")
          expect(restore.at("button").text.squish).to eq("Restore")
          expect(restore.at("input[name='_method']")["value"]).to eq("delete")
          expect(html.at("main ol[aria-label='Activity'] > li").text.squish).to start_with("Archived Avery Admin")
        end

        it "shows stage changes on the timeline" do
          lead = create(:lead)
          travel_to(Time.zone.local(2026, 12, 9, 9, 0)) { lead.change_stage("contacted", by: world.staff_leads) }
          travel_to(Time.zone.local(2026, 12, 9, 11, 0)) { lead.change_stage("lost", by: world.admin, lost_reason: "No budget") }

          get admin_lead_path(lead)

          expect(html.css("main ol[aria-label='Activity'] > li").map { it.text.squish }).to eq([
            "Moved from Contacted to Lost Avery Admin 9 December 2026, 11:00 AM No budget",
            "Moved from New to Contacted Lee Leads 9 December 2026, 9:00 AM"
          ])
        end

        it "offers Convert to client for a current Won lead only" do
          won = create(:lead, :won)
          get admin_lead_path(won)
          expect(html.at("main a:contains('Convert to client')")["href"]).to eq(new_admin_lead_conversion_path(won))

          [ create(:lead, stage: "negotiation"), create(:lead, :won, archived_at: Time.current) ].each do |lead|
            get admin_lead_path(lead)
            expect(html.at("main a:contains('Convert to client')")).to be_nil
          end
        end

        it "shows a converted lead's organisation, date and converter, with no Convert button or stage form" do
          organization = create(:client_organization, name: "Harbour <b>Clinics</b>")
          lead = travel_to(Time.zone.local(2026, 12, 18, 23, 30)) do
            create(:lead, :converted, client_organization: organization, converted_by: world.admin)
          end

          get admin_lead_path(lead)

          expect(html.at("main").text.squish).to include("Converted to Harbour <b>Clinics</b> on 18 December 2026 by Avery Admin")
          expect(html.at("main a:contains('Harbour')")["href"]).to eq(admin_client_organization_path(organization))
          expect(html.css("main b")).to be_empty
          expect(html.at("main a:contains('Convert to client')")).to be_nil
          expect(html.at("main form[action='#{admin_lead_stage_path(lead)}']")).to be_nil
          expect(html.at("main form[action='#{admin_lead_archive_path(lead)}'] button").text.squish).to eq("Archive")
        end

        it "offers no stage or archive controls to someone who cannot change the lead" do
          lead = create(:lead)
          allow_any_instance_of(Admin::LeadPolicy).to receive(:update?).and_return(false)

          get admin_lead_path(lead)

          expect(html.css("main form[action='#{admin_lead_stage_path(lead)}'], main form[action='#{admin_lead_archive_path(lead)}']")).to be_empty
          expect(html.at("main textarea")).to be_present
        end

        it "lists the lead's proposals newest first, with a Draft proposal button" do
          lead = create(:lead)
          create(:proposal, lead: lead, title: "First draft", updated_at: 2.days.ago)
          create(:proposal, lead: lead, title: "Second draft", currency: "USD",
                            items: [ { description: "Design", quantity: "1", unit_amount: "980" } ], updated_at: 1.day.ago)
          create(:proposal, title: "Another lead's")

          get admin_lead_path(lead)

          section = html.at("main section[aria-labelledby=proposals]")
          expect(section.css("table tbody tr th").map { it.text.squish }).to eq([ "Second draft", "First draft" ])
          expect(section.at("table tbody tr td").text.squish).to eq("USD 980.00")
          expect(section.at("a[href='#{new_admin_lead_proposal_path(lead)}']").text.squish).to eq("Draft proposal")
        end

        it "shows an empty state for a lead with no proposals, and no Draft button once archived" do
          lead = create(:lead)

          get admin_lead_path(lead)
          section = html.at("main section[aria-labelledby=proposals]")
          expect(section.at("h3").text).to eq("No proposals yet")
          expect(section.at("a[href='#{new_admin_lead_proposal_path(lead)}']")).to be_present

          lead.archive!(by: world.admin)
          get admin_lead_path(lead)
          expect(html.at("main section[aria-labelledby=proposals] a[href='#{new_admin_lead_proposal_path(lead)}']")).to be_nil
        end

        it "runs the same number of queries however many proposals the lead has" do
          lead = create(:lead)
          count_queries = -> do
            queries = 0
            counter = ->(*, payload) { queries += 1 unless payload[:name].in?(%w[ SCHEMA TRANSACTION ]) || payload[:cached] }
            ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get admin_lead_path(lead) }
            queries
          end
          create(:proposal, lead: lead)
          baseline = count_queries.call

          create(:proposal, lead: lead)
          create(:proposal, lead: lead)

          expect(count_queries.call).to eq(baseline)
          expect(html.css("main section[aria-labelledby=proposals] table tbody tr").size).to eq(3)
        end

        it "answers 404 for a lead that does not exist" do
          get admin_lead_path(SecureRandom.uuid)

          expect(response).to have_http_status(:not_found)
        end
      end
    end
  end

  describe "refusals" do
    %i[ staff_alex staff_sam staff_finance staff_content ].each do |person|
      it "lets #{person} open only a lead assigned to them, and answers 404 for any other" do
        user = world.public_send(person)
        sign_in_as(user)

        lead = create(:lead, assigned_to: user)
        get admin_lead_path(lead)
        expect(response).to have_http_status(:ok)
        expect(html.at("main").text.squish).to include("Assigned to #{user.name}")
        expect(html.at("main form[action='#{admin_lead_stage_path(lead)}']")).to be_present
        expect(html.css("main form[action='#{admin_lead_assignment_path(lead)}'], main select#lead_assigned_to_id")).to be_empty

        expect(html.at("main section[aria-labelledby=proposals]")).to be_nil

        get admin_lead_path(create(:lead))
        expect(response).to have_http_status(:not_found)

        get admin_lead_path(SecureRandom.uuid)
        expect(response).to have_http_status(:not_found)
      end
    end

    it "offers staff who can't manage leads no conversion, and names the organisation of a converted lead without a link" do
      sam = world.staff_sam
      sign_in_as(sam)

      won = create(:lead, :won, assigned_to: sam)
      get admin_lead_path(won)
      expect(response).to have_http_status(:ok)
      expect(html.at("main a:contains('Convert to client')")).to be_nil
      expect(html.at("main a[href='#{new_admin_lead_conversion_path(won)}']")).to be_nil
      expect(html.at("main form[action='#{admin_lead_stage_path(won)}']")).to be_present

      converted = create(:lead, :converted, assigned_to: sam)
      organization = converted.client_organization
      get admin_lead_path(converted)
      expect(response).to have_http_status(:ok)
      expect(html.at("main").text.squish).to include("Converted to #{organization.name} on")
      expect(html.at("main a[href='#{admin_client_organization_path(organization)}']")).to be_nil
      expect(html.at("main form[action='#{admin_lead_stage_path(converted)}']")).to be_nil
    end

    it "refuses client users with 403" do
      sign_in_as(world.acme_owner)

      get admin_leads_path
      expect(response).to have_http_status(:forbidden)

      get admin_lead_path(create(:lead))
      expect(response).to have_http_status(:forbidden)
    end

    it "redirects signed-out visitors to sign in" do
      get admin_leads_path
      expect(response).to redirect_to(login_path)

      get admin_lead_path(create(:lead))
      expect(response).to redirect_to(login_path)
    end
  end
end
