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
          expect(html.text).to include("Restore the lead to edit this draft.")

          save(proposal, title: "Changed")
          expect(response).to have_http_status(:unprocessable_content)
          expect(html.css("[role=alert] li").map { it.text.squish }).to include(Proposal::RESTORE_LEAD)
          expect(proposal.reload.title).not_to eq("Changed")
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
