require "rails_helper"

RSpec.describe "Admin proposals", type: :request do
  def html = Nokogiri::HTML(response.body)
  def rows = html.css("main table tbody tr")
  def titles = rows.map { it.at("th[scope=row]").text.squish }
  def cells(row) = row.css("td").map { it.text.squish }
  def fields = html.css("main dl > div").to_h { [ it.at("dt").text.squish, it.at("dd").text.squish ] }
  def line(quantity, unit_amount, description = "Discovery workshop") = { description: description, quantity: quantity, unit_amount: unit_amount }

  def count_queries(path)
    queries = 0
    counter = ->(*, payload) { queries += 1 unless payload[:name].in?(%w[ SCHEMA TRANSACTION ]) || payload[:cached] }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get path }
    queries
  end

  [ :admin, :staff_leads ].each do |person|
    context "as #{person}" do
      before { sign_in_as(world.public_send(person)) }

      describe "the list" do
        it "shows every proposal, most recently updated first, with who it is for, its total and status" do
          lead = create(:lead, contact_name: "Jordan Lee", company_name: "Harbour & Co.")
          organization = create(:client_organization, name: "Acme Ltd")
          older = create(:proposal, lead: lead, title: "Booking system", items: [ line("2", "1250.00") ], updated_at: 2.days.ago)
          create(:proposal, :for_organization, client_organization: organization, title: "Marketing site", currency: "USD",
                 items: [ line("1", "980.00") ], updated_at: 1.day.ago)

          get admin_proposals_path

          expect(response).to have_http_status(:ok)
          expect(html.at("main h1").text).to eq("Proposals")
          expect(titles).to eq([ "Marketing site", "Booking system" ])
          expect(cells(rows.first)).to start_with("Acme Ltd", "USD 980.00", "Draft")
          expect(cells(rows.last)).to start_with("Jordan Lee (Harbour & Co.)", "NZD 2,500.00", "Draft")
          expect(rows.last.at("th a")["href"]).to eq(admin_proposal_path(older))
          expect(rows.last.at("td a")["href"]).to eq(admin_lead_path(lead))
          expect(rows.first.at("td a")["href"]).to eq(admin_client_organization_path(organization))
          expect(html.at("#app-sidebar nav a[aria-current=page]").text.squish).to eq("Proposals")
        end

        it "names a lead without a company by its contact alone" do
          create(:proposal, lead: create(:lead, contact_name: "Sam Solo", company_name: ""))

          get admin_proposals_path

          expect(cells(rows.first).first).to eq("Sam Solo")
        end

        it "shows an empty state" do
          get admin_proposals_path

          expect(html.at("main table")).to be_nil
          expect(html.at("main h2").text).to eq("No proposals yet")
        end

        it "shows titles and names as text" do
          create(:proposal, title: "<script>alert(1)</script>", lead: create(:lead, contact_name: "<b>Bold</b>"))

          get admin_proposals_path

          expect(response.body).not_to include("<script>alert(1)</script>", "<b>Bold</b>")
          expect(titles).to eq([ "<script>alert(1)</script>" ])
        end

        it "pages through the list, and sends a page past the end to the last page" do
          stub_const("Admin::ProposalsController::PER_PAGE", 2)
          3.times { |n| create(:proposal, title: "Proposal #{n}", updated_at: n.days.ago) }

          get admin_proposals_path
          expect(titles).to eq([ "Proposal 0", "Proposal 1" ])

          get admin_proposals_path(page: "2")
          expect(titles).to eq([ "Proposal 2" ])

          get admin_proposals_path(page: "9")
          expect(response).to redirect_to(admin_proposals_path(page: 2))

          get admin_proposals_path(page: "x")
          expect(titles).to eq([ "Proposal 0", "Proposal 1" ])
        end

        it "loads every row's lead and organisation up front" do
          create(:proposal)
          create(:proposal, :for_organization)
          baseline = count_queries(admin_proposals_path)

          create(:proposal)
          create(:proposal, :for_organization)
          create(:proposal, :for_organization)

          expect(count_queries(admin_proposals_path)).to eq(baseline)
          expect(rows.size).to eq(5)
        end
      end

      describe "the preview" do
        it "shows every field, the lines and the totals" do
          proposal = create(:proposal, title: "Booking system", recipient_name: "Jordan Lee", recipient_email: "jordan@example.test",
                            scope: "Three clinics\nOne booking flow", deliverables: "A booking site", billing_model: "hourly",
                            expires_on: Date.new(2027, 1, 31), payment_terms: "20th of the month", terms_and_conditions: "Our terms",
                            tax_rate_percent: "15", tax_label: "GST",
                            items: [ line("1.5", "333.33", "Design"), line("2", "100.00", "Build") ])

          get admin_proposal_path(proposal)

          expect(response).to have_http_status(:ok)
          expect(html.at("main h1").text).to eq("Booking system")
          expect(fields).to include("Name" => "Jordan Lee", "Email" => "jordan@example.test", "Timeline" => "Not given",
                                    "Billing model" => "Hourly", "Currency" => "NZD", "Expiry date" => "31 January 2027",
                                    "Payment terms" => "20th of the month", "Subtotal" => "NZD 700.00",
                                    "GST (15%)" => "NZD 105.00", "Total" => "NZD 805.00")
          expect(html.at("main dd.whitespace-pre-line").text).to eq("Three clinics\nOne booking flow")
          expect(rows.map { [ it.at("th").text.squish, *cells(it) ] })
            .to eq([ [ "Design", "1.5", "NZD 333.33", "NZD 500.00" ], [ "Build", "2", "NZD 100.00", "NZD 200.00" ] ])
          expect(html.css("main p").map { it.text.squish }).to include("Our terms")
        end

        it "says when there are no lines and no tax" do
          proposal = create(:proposal)

          get admin_proposal_path(proposal)

          expect(html.css("main h3").map(&:text)).to include("No lines yet")
          expect(fields).to include("No tax" => "NZD 0.00", "Total" => "NZD 0.00")
        end

        it "offers Edit and Issue proposal on a draft" do
          proposal = create(:proposal)

          get admin_proposal_path(proposal)

          expect(html.at("main a[href='#{new_admin_proposal_issue_path(proposal)}']").text.squish).to eq("Issue proposal")
          expect(html.at("main a[href='#{edit_admin_proposal_path(proposal)}']")).to be_present
          expect(html.text).not_to include("Issued")
        end

        it "shows an issued proposal's number and issue date, with neither Edit nor Issue" do
          proposal = travel_to(Time.zone.local(2026, 12, 14, 9)) { create(:proposal, :issued) }

          get admin_proposal_path(proposal)

          expect(html.at("main").text.squish).to include("#{proposal.number} · Issued 14 December 2026")
          expect(html.at("main span.status-badge, main .badge")&.text&.squish).to eq("Sent")
          expect(html.at("main a[href='#{edit_admin_proposal_path(proposal)}']")).to be_nil
          expect(html.at("main a[href='#{new_admin_proposal_issue_path(proposal)}']")).to be_nil
        end

        it "shows when the recipient first viewed it, and only once they have" do
          viewed = travel_to(Time.zone.local(2026, 12, 14, 9)) { create(:proposal, :issued) }
          sent = create(:proposal, :issued)
          viewed.update!(status: "viewed", first_viewed_at: Time.zone.local(2026, 12, 15, 14, 5))

          get admin_proposal_path(viewed)

          expect(html.at("main").text.squish).to include("#{viewed.number} · Issued 14 December 2026 · First viewed 15 December 2026, 2:05 PM")
          expect(html.at("main time[datetime='#{viewed.first_viewed_at.iso8601}']")).to be_present
          expect(html.at("main span.status-badge, main .badge")&.text&.squish).to eq("Viewed")

          get admin_proposal_path(sent)

          expect(html.at("main").text).not_to include("First viewed")
        end

        it "shows a viewed proposal's status in the list, on the lead page and on the organisation's Proposals tab" do
          for_lead = create(:proposal, :viewed, title: "Lead proposal")
          for_organization = create(:proposal, :for_organization, :viewed, title: "Organisation proposal")

          [ admin_proposals_path, admin_lead_path(for_lead.lead),
            admin_client_organization_proposals_path(for_organization.client_organization) ].each do |path|
            get path

            expect(response).to have_http_status(:ok)
            expect(html.at("main").text).to include("Viewed")
          end
        end

        it "shows the recipient's acceptance: when, by whom, as text" do
          accepted = travel_to(Time.zone.local(2026, 12, 14, 9)) { create(:proposal, :viewed) }
          create(:proposal_acceptance, proposal: accepted, signer_name: "<b>Aroha</b> Ngata", signer_email: "aroha@example.test",
                                       decided_at: Time.zone.local(2026, 12, 16, 11, 20))
          accepted.update!(status: "accepted", accepted_at: Time.zone.local(2026, 12, 16, 11, 20))

          get admin_proposal_path(accepted)

          main = html.at("main")
          expect(main.text.squish)
            .to include("#{accepted.number} · Issued 14 December 2026 · First viewed 14 December 2026, 9:00 AM · Accepted 16 December 2026")
          expect(main.at("time[datetime='#{accepted.proposal_acceptance.decided_at.iso8601}']")).to be_present
          expect(main.at("span.status-badge, .badge")&.text&.squish).to eq("Accepted")
          card = main.css("section, div").find { it.at("h2")&.text&.squish == "Recipient's decision" }
          expect(card.text.squish).to include("Decision Accepted", "Decided 16 December 2026, 11:20 AM", "Name <b>Aroha</b> Ngata",
                                              "Email aroha@example.test")
          expect(card.text).not_to include("Reason")
          expect(response.body).not_to include("<b>Aroha</b>")
        end

        it "shows the recipient's rejection with its reason, or says none was given" do
          rejected = create(:proposal, :rejected)
          ProposalAcceptance.where(proposal: rejected).update_all(reason: "Budget moved.\nNext year, maybe.")

          get admin_proposal_path(rejected)

          expect(html.at("main").text.squish).to include("· Rejected", "Decision Rejected", "Reason Budget moved.")
          expect(html.at("main span.status-badge, main .badge")&.text&.squish).to eq("Rejected")

          ProposalAcceptance.where(proposal: rejected).update_all(reason: nil)
          get admin_proposal_path(rejected)

          expect(html.at("main").text.squish).to include("Reason No reason given")
        end

        it "shows no decision before there is one" do
          get admin_proposal_path(create(:proposal, :viewed))

          expect(html.at("main").text).not_to include("Recipient's decision")
        end

        it "shows an accepted or rejected proposal's status in the list, on the lead page and on the organisation's Proposals tab" do
          accepted = create(:proposal, :accepted, title: "Lead proposal")
          rejected = create(:proposal, :for_organization, :rejected, title: "Organisation proposal")

          get admin_proposals_path
          expect(html.at("main").text).to include("Accepted", "Rejected")

          get admin_lead_path(accepted.lead)
          expect(html.at("main").text).to include("Accepted")

          get admin_client_organization_proposals_path(rejected.client_organization)
          expect(html.at("main").text).to include("Rejected")
        end

        describe "expiry and revisions" do
          def revise_button(proposal) = html.at("main form[action='#{admin_proposal_revision_path(proposal)}'] button")

          it "offers Revise on an issued proposal that wasn't accepted, and not on a draft or an accepted one" do
            %i[ issued viewed rejected expired ].each do |state|
              proposal = create(:proposal, state)
              get admin_proposal_path(proposal)
              expect(revise_button(proposal)&.text&.squish).to eq("Revise"), "no Revise for a #{state} proposal"
            end

            [ create(:proposal), create(:proposal, :accepted) ].each do |proposal|
              get admin_proposal_path(proposal)
              expect(revise_button(proposal)).to be_nil
            end
          end

          it "shows when a proposal expired, and its status in the list" do
            proposal = travel_to(Time.zone.local(2026, 12, 1, 9)) { create(:proposal, :issued, title: "Lapsed") }
            proposal.update!(status: "expired", expired_at: Time.zone.local(2026, 12, 16, 0, 15))

            get admin_proposal_path(proposal)

            expect(html.at("main").text.squish).to include("#{proposal.number} · Issued 1 December 2026 · Expired 16 December 2026")
            expect(html.at("main time[datetime='#{proposal.expired_at.iso8601}']")).to be_present
            expect(html.at("main span.status-badge, main .badge")&.text&.squish).to eq("Expired")

            get admin_proposals_path
            expect(html.at("main").text).to include("Expired")
          end

          it "links a revision and its original both ways, and offers Open revision instead of Revise" do
            original = create(:proposal, :rejected)
            revision = create(:proposal, lead: original.lead, revision_of: original)

            get admin_proposal_path(original)

            expect(html.at("main").text.squish).to include("Revised as a draft")
            expect(html.css("main a[href='#{admin_proposal_path(revision)}']").map { it.text.squish }).to contain_exactly("Open revision", "a draft")
            expect(revise_button(original)).to be_nil

            get admin_proposal_path(revision)

            expect(html.at("main").text.squish).to include("Revision of #{original.number}")
            expect(html.at("main a[href='#{admin_proposal_path(original)}']").text.squish).to eq(original.number)

            revision.update_columns(status: "sent", number: "PRO-2026-0099", issued_at: Time.current, snapshot: {}, snapshot_digest: "a" * 64)
            get admin_proposal_path(original)
            expect(html.at("main").text.squish).to include("Revised as PRO-2026-0099")
          end

          it "asks for the lead or client to be restored before revising" do
            proposal = create(:proposal, :rejected).tap { it.lead.archive!(by: world.admin) }

            get admin_proposal_path(proposal)

            expect(html.at("main").text.squish).to include("Restore the lead to revise this proposal.")
            expect(revise_button(proposal)).to be_nil
          end
        end

        it "offers the PDF as a download the browser follows, also while the lead is archived" do
          proposal = create(:proposal)

          get admin_proposal_path(proposal)
          link = html.at("main a[href='#{admin_proposal_pdf_path(proposal)}']")
          expect(link.text.squish).to eq("Download PDF")
          expect(link["data-turbo"]).to eq("false")

          proposal.lead.archive!(by: world.admin)
          get admin_proposal_path(proposal)
          expect(html.at("main a[href='#{admin_proposal_pdf_path(proposal)}']")).to be_present
        end

        it "shows user text as text" do
          proposal = create(:proposal, title: "<script>alert(1)</script>", scope: "<img src=x onerror=alert(1)>",
                            items: [ line("1", "10", "<i>line</i>") ])

          get admin_proposal_path(proposal)

          expect(response.body).not_to include("<script>alert(1)</script>", "<img src=x", "<i>line</i>")
          expect(html.at("main h1").text).to eq("<script>alert(1)</script>")
        end

        it "loads the lines with one query however many there are" do
          proposal = create(:proposal, items: [ line("1", "10") ])
          baseline = count_queries(admin_proposal_path(proposal))

          proposal.update_draft(proposal_items_attributes: [ line("1", "20"), line("1", "30") ])

          expect(count_queries(admin_proposal_path(proposal))).to eq(baseline)
          expect(rows.size).to eq(3)
        end

        describe "milestones" do
          def section = html.at("main section[aria-labelledby=milestones]")
          def milestone_rows = section.css("table tbody tr").map { [ it.at("th").text.squish, *cells(it) ] }

          it "shows a percentage schedule with descriptions, due dates, percentages and amounts" do
            proposal = create(:proposal, items: [ line("1", "100.01") ],
                                         milestones: [ { title: "Deposit", description: "On signing\nNon-refundable", percentage: "50",
                                                         due_on: Date.new(2027, 2, 1) },
                                                       { title: "Launch", percentage: "50" } ])

            get admin_proposal_path(proposal)

            expect(section.at("h2").text).to eq("Milestones")
            expect(section.css("thead th").map { it.text.squish }).to eq([ "Milestone", "Due date", "Percentage", "Amount" ])
            expect(milestone_rows).to eq([ [ "Deposit On signing Non-refundable", "1 February 2027", "50%", "NZD 50.01" ],
                                           [ "Launch", "Not set", "50%", "NZD 50.00" ] ])
            expect(section.at("th .whitespace-pre-line").text).to eq("On signing\nNon-refundable")
            expect(section.at("time")["datetime"]).to eq("2027-02-01")
          end

          it "leaves the percentage out of a fixed schedule" do
            proposal = create(:proposal, items: [ line("1", "100.00") ], milestone_split: "amount",
                                         milestones: [ { title: "Deposit", amount: "40" }, { title: "Launch", amount: "60" } ])

            get admin_proposal_path(proposal)

            expect(section.css("thead th").map { it.text.squish }).to eq([ "Milestone", "Due date", "Amount" ])
            expect(milestone_rows).to eq([ [ "Deposit", "Not set", "NZD 40.00" ], [ "Launch", "Not set", "NZD 60.00" ] ])
          end

          it "says when a schedule-billed draft has no milestones, and shows nothing for an Hourly draft" do
            get admin_proposal_path(create(:proposal, billing_model: "milestone"))
            expect(section.at("h3").text).to eq("No milestones yet")

            get admin_proposal_path(create(:proposal, billing_model: "hourly"))
            expect(section).to be_nil
          end

          it "shows milestone text as text" do
            proposal = create(:proposal, milestones: [ { title: "<script>alert(1)</script>", description: "<img src=x onerror=alert(1)>",
                                                         percentage: "100" } ])

            get admin_proposal_path(proposal)

            expect(response.body).not_to include("<script>alert(1)</script>", "<img src=x")
            expect(section.at("tbody th").text).to include("<script>alert(1)</script>", "<img src=x onerror=alert(1)>")
          end

          it "loads the milestones with one query however many there are" do
            proposal = create(:proposal, milestones: [ { percentage: "100" } ])
            baseline = count_queries(admin_proposal_path(proposal))

            proposal.update_draft(proposal_milestones_attributes: [ { id: proposal.proposal_milestones.first.id, percentage: "40" },
                                                                    { title: "Build", percentage: "30" }, { title: "Launch", percentage: "30" } ])

            expect(count_queries(admin_proposal_path(proposal))).to eq(baseline)
            expect(milestone_rows.size).to eq(3)
          end
        end

        it "answers 404 for an unknown proposal" do
          get admin_proposal_path(SecureRandom.uuid)

          expect(response).to have_http_status(:not_found)
        end
      end

      describe "editing" do
        def save(proposal, **attributes) = patch(admin_proposal_path(proposal), params: { proposal: attributes })
        def value(id) = html.at("##{id}")&.[]("value")

        it "shows the saved draft in the form, with its lines and an Edit link on the preview" do
          proposal = create(:proposal, title: "Booking system", tax_rate_percent: "12.5", tax_label: "GST",
                            items: [ line("1.5", "333.33", "Design") ])

          get admin_proposal_path(proposal)
          expect(html.at("main a[href='#{edit_admin_proposal_path(proposal)}']").text.squish).to eq("Edit")

          get edit_admin_proposal_path(proposal)

          expect(response).to have_http_status(:ok)
          expect(html.at("main h1").text).to eq("Edit draft proposal")
          expect(value("proposal_title")).to eq("Booking system")
          expect(value("proposal_tax_rate_percent")).to eq("12.5")
          expect(value("proposal_proposal_items_attributes_0_description")).to eq("Design")
          expect(value("proposal_proposal_items_attributes_0_unit_amount")).to eq("333.33")
          expect(value("proposal_proposal_items_attributes_0_id")).to eq(proposal.proposal_items.first.id)
          expect(html.css("main [data-line-items-target=list] fieldset legend").map(&:text)).to eq([ "Line 1" ])
          expect(html.css("main [data-line-items-target=list] [data-line-field=amount]").map { it.text.squish }).to eq([ "NZD 500.00" ])
        end

        it "shows the saved schedule in the form, split by percentage, with previews and the running sum" do
          proposal = create(:proposal, items: [ line("1", "100.01") ],
                                       milestones: [ { title: "Deposit", percentage: "50", due_on: Date.new(2027, 2, 1) },
                                                     { title: "Launch", percentage: "50" } ])

          get edit_admin_proposal_path(proposal)

          section = html.at("main [data-milestones-target=section]")
          expect(section["hidden"]).to be_nil
          expect(html.at("#proposal_milestone_split option[selected]").text).to eq("Percentage")
          expect(value("proposal_proposal_milestones_attributes_0_title")).to eq("Deposit")
          expect(value("proposal_proposal_milestones_attributes_0_percentage")).to eq("50")
          expect(value("proposal_proposal_milestones_attributes_0_due_on")).to eq("2027-02-01")
          expect(value("proposal_proposal_milestones_attributes_1_id")).to eq(proposal.proposal_milestones.last.id)
          expect(section.css("[data-milestones-target=list] fieldset legend").map(&:text)).to eq([ "Milestone 1", "Milestone 2" ])
          expect(section.css("[data-milestones-target=list] [data-milestone-field=amountPreview]").map { it.text.squish })
            .to eq([ "NZD 50.01", "NZD 50.00" ])
          expect(section.css("[data-milestones-target=list] [data-milestone-field=amountInput]").map { it["hidden"] }).to all(be_present)
          expect(section.at("[data-milestones-target=summary]").text.squish).to eq("Percentages add up to 100%.")
          expect(section.at("[data-milestones-target=hourlyNote]")["hidden"]).to be_present
        end

        it "shows a fixed schedule with its amount inputs and the amounts against the total" do
          proposal = create(:proposal, items: [ line("1", "100.00") ], milestone_split: "amount",
                                       milestones: [ { amount: "40" }, { amount: "60" } ])

          get edit_admin_proposal_path(proposal)

          expect(html.at("#proposal_milestone_split option[selected]").text).to eq("Fixed amount")
          expect(value("proposal_proposal_milestones_attributes_0_amount")).to eq("40.00")
          expect(html.css("main [data-milestones-target=list] [data-milestone-field=percentageInput]").map { it["hidden"] }).to all(be_present)
          expect(html.css("main [data-milestones-target=list] [data-milestone-field=amountInput]").map { it["hidden"] }).to all(be_nil)
          expect(html.at("main [data-milestones-target=summary]").text.squish).to eq("Amounts add up to NZD 100.00. The total is NZD 100.00.")
        end

        it "switches a schedule to fixed amounts and removes a milestone" do
          proposal = create(:proposal, items: [ line("1", "100.00") ], milestones: [ { percentage: "30" }, { percentage: "30" }, { percentage: "40" } ])
          first, dropped, last = proposal.proposal_milestones.to_a

          save(proposal, milestone_split: "amount",
                         proposal_milestones_attributes: { "0" => { id: first.id, title: "Deposit", amount: "25.00" },
                                                           "1" => { id: dropped.id, _destroy: "1" },
                                                           "2" => { id: last.id, title: "Launch", amount: "75.00" } })

          expect(response).to redirect_to(admin_proposal_path(proposal))
          expect(proposal.proposal_milestones.reload.map { [ it.position, it.title, it.percentage_bps, it.amount_cents ] })
            .to eq([ [ 1, "Deposit", nil, 2_500 ], [ 2, "Launch", nil, 7_500 ] ])
          expect(ProposalMilestone.exists?(dropped.id)).to be(false)
        end

        it "refuses fixed amounts that don't add up to the total, linking the error to Split by" do
          proposal = create(:proposal, items: [ line("1", "100.00") ], milestones: [ { percentage: "100" } ])

          save(proposal, milestone_split: "amount",
                         proposal_milestones_attributes: { "0" => { id: proposal.proposal_milestones.first.id, amount: "90.00" } })

          expect(response).to have_http_status(:unprocessable_content)
          expect(html.at("[role=alert] li a[href='#proposal_milestone_split']").text.squish)
            .to eq("Milestone amounts must add up to the proposal total.")
          expect(html.at("main [data-milestones-target=summary]").text.squish).to eq("Amounts add up to NZD 90.00. The total is NZD 100.00.")
          expect(proposal.proposal_milestones.reload.first.percentage_bps).to eq(10_000)
        end

        it "refuses a total too small to split, linking the error to Split by (F-53)" do
          proposal = create(:proposal, items: [ line("1", "0.03") ])
          shares = %w[ 16.67 16.67 16.67 16.67 16.66 16.66 ]

          save(proposal, proposal_milestones_attributes: shares.each_with_index.to_h { |share, index| [ index.to_s, { title: "Part #{index + 1}", percentage: share } ] })

          expect(response).to have_http_status(:unprocessable_content)
          expect(html.at("[role=alert] li a[href='#proposal_milestone_split']").text.squish)
            .to eq("Milestone percentages can't split a total this small. Use fewer milestones.")
          expect(proposal.proposal_milestones.reload).to be_empty
        end

        it "refuses an unknown way of splitting, linking the error to Split by (F-53)" do
          proposal = create(:proposal, items: [ line("1", "100.00") ])

          save(proposal, milestone_split: "barter", proposal_milestones_attributes: { "0" => { title: "Deposit", percentage: "100" } })

          expect(response).to have_http_status(:unprocessable_content)
          expect(html.at("[role=alert] li a[href='#proposal_milestone_split']").text.squish).to eq("Split by must be Percentage or Fixed amount")
          expect(html.at("#proposal_milestone_split")["aria-invalid"]).to eq("true")
          expect(proposal.proposal_milestones.reload).to be_empty
        end

        it "refuses Hourly while milestones remain, then saves once they are removed" do
          proposal = create(:proposal, items: [ line("1", "100.00") ], milestones: [ { percentage: "100" } ])
          milestone = proposal.proposal_milestones.first

          save(proposal, billing_model: "hourly")

          expect(response).to have_http_status(:unprocessable_content)
          expect(html.at("[role=alert] li a[href='#proposal_billing_model']").text.squish)
            .to eq("Billing model can't be Hourly while there are milestones. Remove them, or choose another billing model.")
          expect(html.at("main [data-milestones-target=section]")["hidden"]).to be_nil
          expect(html.at("main [data-milestones-target=hourlyNote]")["hidden"]).to be_nil
          expect(proposal.reload.billing_model).to eq("fixed_price")

          save(proposal, billing_model: "hourly", proposal_milestones_attributes: { "0" => { id: milestone.id, _destroy: "1" } })

          expect(response).to redirect_to(admin_proposal_path(proposal))
          expect(proposal.reload.billing_model).to eq("hourly")
          expect(proposal.proposal_milestones).to be_empty
        end

        it "hides the Milestones card for an Hourly draft without milestones" do
          get edit_admin_proposal_path(create(:proposal, billing_model: "hourly"))

          expect(html.at("main [data-milestones-target=section]")["hidden"]).to be_present
        end

        it "answers 404 for a milestone belonging to another proposal, changing nothing" do
          proposal = create(:proposal, milestones: [ { percentage: "100" } ])
          other = create(:proposal, milestones: [ { title: "Theirs", percentage: "100" } ])

          save(proposal, proposal_milestones_attributes: { "0" => { id: other.proposal_milestones.first.id, title: "Taken" } })

          expect(response).to have_http_status(:not_found)
          expect(other.proposal_milestones.first.reload.title).to eq("Theirs")
        end

        it "offers a blank line when the draft has none" do
          get edit_admin_proposal_path(create(:proposal))

          expect(value("proposal_proposal_items_attributes_0_description")).to be_nil
          expect(html.at("#proposal_proposal_items_attributes_0_description")).to be_present
          expect(html.at("#proposal_proposal_items_attributes_0_id")).to be_nil
        end

        it "saves changes, adds, changes and removes lines, and works the totals out again" do
          proposal = create(:proposal, items: [ line("1", "10", "Keep"), line("1", "20", "Drop") ])
          keep, drop = proposal.proposal_items.to_a

          save(proposal, title: "Renamed", currency: "USD", tax_rate_percent: "10", tax_label: "Sales tax",
                         proposal_items_attributes: { "0" => { id: keep.id, description: "Keep", quantity: "3", unit_amount: "10" },
                                                      "1" => { id: drop.id, _destroy: "1" },
                                                      "2" => { description: "New", quantity: "1", unit_amount: "5.05" } })

          expect(response).to redirect_to(admin_proposal_path(proposal))
          expect(flash[:notice]).to eq("Saved Renamed.")
          expect(proposal.reload).to have_attributes(title: "Renamed", currency: "USD", tax_rate_bps: 1000, tax_label: "Sales tax",
                                                     subtotal_cents: 3_505, tax_cents: 300 + 51, total_cents: 3_856)
          expect(proposal.proposal_items.map { [ it.position, it.description ] }).to eq([ [ 1, "Keep" ], [ 2, "New" ] ])
          expect(ProposalItem.exists?(drop.id)).to be(false)
        end

        it "takes no totals, status or owner from the form" do
          proposal = create(:proposal, items: [ line("1", "10") ])
          lead = proposal.lead

          save(proposal, total_cents: 1, status: "sent", lead_id: create(:lead).id, client_organization_id: world.acme.id,
                         created_by_id: world.staff_sam.id)

          expect(proposal.reload).to have_attributes(total_cents: 1_000, status: "draft", lead: lead, client_organization: nil)
          expect(proposal.created_by).not_to eq(world.staff_sam)
        end

        it "answers 404 for a line belonging to another proposal, changing nothing" do
          proposal = create(:proposal, items: [ line("1", "10") ])
          other = create(:proposal, items: [ line("1", "99") ])

          save(proposal, proposal_items_attributes: { "0" => { id: other.proposal_items.first.id, quantity: "5" } })

          expect(response).to have_http_status(:not_found)
          expect(other.proposal_items.first.reload.quantity).to eq(1)
          expect(other.reload.total_cents).to eq(9_900)
        end

        it "shows what's wrong and keeps a removed line removed" do
          proposal = create(:proposal, title: "Saved title", items: [ line("1", "10", "First"), line("1", "20", "Second") ])
          first, second = proposal.proposal_items.to_a

          save(proposal, title: "", proposal_items_attributes: { "0" => { id: first.id, _destroy: "1" },
                                                                 "1" => { id: second.id, quantity: "0" } })

          expect(response).to have_http_status(:unprocessable_content)
          expect(html.css("[role=alert] li").map { it.text.squish }).to include("Title can't be blank", "Line 1: Quantity must be greater than 0")
          expect(html.at("[role=alert] li a[href='#proposal_proposal_items_attributes_1_quantity']")).to be_present
          lines = html.css("main [data-line-items-target=list] > fieldset")
          expect(lines.first["hidden"]).to be_present
          expect(value("proposal_proposal_items_attributes_0__destroy")).to eq("1")
          expect(lines.last["hidden"]).to be_nil
          expect(lines.last.at("legend").text).to eq("Line 1")
          expect(html.at("main h1").text).to eq("Edit draft proposal")
          expect(html.css("nav[aria-label=Breadcrumb] a, nav[aria-label=Breadcrumb] li").map { it.text.squish }).to include("Saved title")
          expect(proposal.reload.proposal_items.count).to eq(2)
        end

        it "refuses changes while the lead is archived, and hides the Edit link" do
          proposal = create(:proposal)
          proposal.lead.archive!(by: world.admin)

          get admin_proposal_path(proposal)
          expect(html.at("main a[href='#{edit_admin_proposal_path(proposal)}']")).to be_nil
          expect(html.at("main a[href='#{new_admin_proposal_issue_path(proposal)}']")).to be_nil
          expect(html.text).to include("Restore the lead to edit this draft.")

          save(proposal, title: "Changed")
          expect(response).to have_http_status(:unprocessable_content)
          expect(html.css("[role=alert] li").map { it.text.squish }).to include(Proposal::RESTORE_LEAD)
          expect(proposal.reload.title).not_to eq("Changed")
        end

        it "sends an issued proposal's edit page and saves back to its preview, changing nothing" do
          proposal = create(:proposal, :issued, title: "Kept")

          get edit_admin_proposal_path(proposal)
          expect(response).to redirect_to(admin_proposal_path(proposal))
          expect(flash[:alert]).to eq("Issued proposals can't be edited.")

          save(proposal, title: "Changed")
          expect(response).to redirect_to(admin_proposal_path(proposal))
          expect(response).to have_http_status(:see_other)
          expect(flash[:alert]).to eq("Issued proposals can't be edited.")
          expect(proposal.reload.title).to eq("Kept")
        end

        it "refuses a save that finds the proposal issued under its lock" do
          proposal = create(:proposal, title: "Kept")
          issue_meanwhile = lambda do
            Proposal.where(id: proposal.id).update_all(status: "sent", number: "PRO-2026-9999", issued_at: Time.current, snapshot: {},
                                                       snapshot_digest: "a" * 64)
          end
          allow_any_instance_of(Proposal).to receive(:with_lock).and_wrap_original do |original, *args, &block|
            issue_meanwhile.call
            original.call(*args, &block)
          end

          save(proposal, title: "Changed")

          expect(response).to redirect_to(admin_proposal_path(proposal))
          expect(flash[:alert]).to eq("Issued proposals can't be edited.")
          expect(proposal.reload.title).to eq("Kept")
        end

        it "answers 404 for an unknown proposal" do
          get edit_admin_proposal_path(SecureRandom.uuid)
          expect(response).to have_http_status(:not_found)

          patch admin_proposal_path(SecureRandom.uuid), params: { proposal: { title: "x" } }
          expect(response).to have_http_status(:not_found)
        end
      end
    end
  end

  describe "staff who cannot manage leads" do
    before { sign_in_as(world.staff_sam) }

    it "are refused the list and a preview with 403, even for a proposal on a lead assigned to them" do
      proposal = create(:proposal, lead: create(:lead, assigned_to: world.staff_sam))

      get admin_proposals_path
      expect(response).to have_http_status(:forbidden)

      get admin_proposal_path(proposal)
      expect(response).to have_http_status(:forbidden)

      get admin_proposal_path(SecureRandom.uuid)
      expect(response).to have_http_status(:forbidden)

      get edit_admin_proposal_path(proposal)
      expect(response).to have_http_status(:forbidden)

      patch admin_proposal_path(proposal), params: { proposal: { title: "Changed" } }
      expect(response).to have_http_status(:forbidden)
      expect(proposal.reload.title).not_to eq("Changed")
    end
  end
end
