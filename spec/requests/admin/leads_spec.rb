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

        it "lists every lead newest first, with stage, source, company, service and received time" do
          travel_to(Time.zone.local(2026, 12, 6, 9, 15)) do
            create(:lead, contact_name: "Older Lead", source: "referral", stage: "qualified", company_name: nil)
          end
          travel_to(Time.zone.local(2026, 12, 7, 14, 30)) do
            create(:lead, contact_name: "Newer Lead", company_name: "Harbour & Co.", service_choice: service.id)
          end

          get admin_leads_path

          expect(response).to have_http_status(:ok)
          expect(html.at("main h1").text).to eq("Leads")
          expect(html.at("main table caption").text).to eq("Leads")
          expect(html.css("main table thead th").map(&:text)).to eq(%w[ Name Stage Source Company Service Received ])
          expect(names).to eq([ "Newer Lead", "Older Lead" ])
          expect(rows.first.at("th a")["href"]).to eq(admin_lead_path(Lead.find_by!(contact_name: "Newer Lead")))
          expect(rows.first.css("td").map { it.text.squish })
            .to eq([ "New", "Website", "Harbour & Co.", "Business websites", "7 December 2026, 2:30 PM" ])
          expect(rows.first.at("time")["datetime"]).to eq("2026-12-07T14:30:00+13:00")
          expect(rows.last.css("td").map { it.text.squish }.first(3)).to eq([ "Qualified", "Referral", "Not given" ])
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

          expect(html.at("main h2").text).to eq("No leads yet")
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

    it "keeps Leads out of the sidebar for staff who cannot manage leads" do
      sign_in_as(world.staff_sam)

      get admin_root_path

      expect(sidebar_labels).not_to include("Leads")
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
          expect(html.at("main").text.squish).to include("Stage: New", "Source: Website", "Received 7 December 2026, 2:30 PM")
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
          expect(html.at("main form")["action"]).to eq(admin_lead_activities_path(lead))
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
          expect(html.at("main h3").text).to eq("No activity yet")
        end

        it "offers no note form to someone who cannot add notes" do
          allow_any_instance_of(Admin::LeadActivityPolicy).to receive(:create?).and_return(false)

          get admin_lead_path(create(:lead))

          expect(html.css("main form")).to be_empty
          expect(html.at("main h2#activity")).to be_present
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
      it "refuses #{person} the list and every lead with 403, even one that does not exist" do
        sign_in_as(world.public_send(person))

        get admin_leads_path
        expect(response).to have_http_status(:forbidden)

        get admin_lead_path(create(:lead))
        expect(response).to have_http_status(:forbidden)

        get admin_lead_path(SecureRandom.uuid)
        expect(response).to have_http_status(:forbidden)
      end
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
