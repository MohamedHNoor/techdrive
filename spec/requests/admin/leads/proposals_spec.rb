require "rails_helper"

RSpec.describe "Admin lead proposals", type: :request do
  def html = Nokogiri::HTML(response.body)
  def value(id) = html.at("##{id}")&.[]("value")
  def summary = html.css("[role=alert] li").map { [ it.text.squish, it.at("a")&.[]("href") ] }

  def draft(lead, items: {}, **attributes)
    post admin_lead_proposals_path(lead), params: { proposal: {
      title: "Booking system", recipient_name: "Jordan Lee", recipient_email: "jordan@example.test",
      billing_model: "fixed_price", currency: "NZD", proposal_items_attributes: items, **attributes
    } }
  end

  let!(:lead) { create(:lead, contact_name: "Jordan Lee", email: "jordan@example.test", country: "NZ") }

  [ :admin, :staff_leads ].each do |person|
    context "as #{person}" do
      let!(:user) { world.public_send(person) }

      before { sign_in_as(user) }

      describe "the new form" do
        it "is addressed to the lead's contact in the currency of the lead's country, with one blank line" do
          get new_admin_lead_proposal_path(lead)

          expect(response).to have_http_status(:ok)
          expect(html.at("main h1").text).to eq("New proposal")
          expect(value("proposal_recipient_name")).to eq("Jordan Lee")
          expect(value("proposal_recipient_email")).to eq("jordan@example.test")
          expect(html.at("#proposal_currency option[selected]").text).to eq("NZD")
          expect(html.at("#proposal_billing_model option[selected]")).to be_nil
          expect(html.css("main [data-line-items-target=list] fieldset legend").map(&:text)).to eq([ "Line 1" ])
          expect(html.at("main template")).to be_present
          expect(html.at("main form")["action"]).to eq(admin_lead_proposals_path(lead))
          expect(html.at("#app-sidebar nav a[aria-current=page]").text.squish).to eq("Leads")
        end

        it "has a hidden Milestones card, split by percentage, until a billing model with a schedule is chosen" do
          get new_admin_lead_proposal_path(lead)

          section = html.at("main [data-milestones-target=section]")
          expect(section["hidden"]).to be_present
          expect(section.at("legend").text).to eq("Milestones")
          expect(html.at("#proposal_milestone_split option[selected]").text).to eq("Percentage")
          expect(section.css("[data-milestones-target=list] fieldset")).to be_empty
          expect(section.at("template[data-milestones-target=template] input[name='proposal[proposal_milestones_attributes][NEW_MILESTONE][title]']"))
            .to be_present
          expect(section.at("[data-milestones-target=addButton]")["hidden"]).to be_present
        end

        it "defaults to USD for a lead outside New Zealand" do
          get new_admin_lead_proposal_path(create(:lead, country: "AU"))

          expect(html.at("#proposal_currency option[selected]").text).to eq("USD")
        end

        it "sends an archived lead's page back with the reason" do
          lead.archive!(by: user)

          get new_admin_lead_proposal_path(lead)

          expect(response).to redirect_to(admin_lead_path(lead))
          expect(flash[:alert]).to eq("Restore this lead before drafting or editing its proposals.")
        end
      end

      describe "drafting" do
        it "saves the draft with its lines and totals worked out on the server, ignoring a blank line" do
          expect {
            draft(lead, tax_rate_percent: "15", tax_label: "GST", scope: "Three clinics",
                  items: { "0" => { description: "Design", quantity: "1.5", unit_amount: "333.33" },
                           "1" => { description: "", quantity: "", unit_amount: "" },
                           "2" => { description: "Build", quantity: "2", unit_amount: "1,000" } })
          }.to change(Proposal, :count).by(1)

          proposal = Proposal.last
          expect(response).to redirect_to(admin_proposal_path(proposal))
          expect(flash[:notice]).to eq("Saved draft proposal.")
          expect(proposal).to have_attributes(lead: lead, client_organization: nil, created_by: user, status: "draft",
                                              title: "Booking system", scope: "Three clinics", tax_rate_bps: 1500, tax_label: "GST",
                                              subtotal_cents: 250_000, tax_cents: 7_500 + 30_000, total_cents: 287_500)
          expect(proposal.proposal_items.map { [ it.position, it.description, it.amount_cents ] })
            .to eq([ [ 1, "Design", 50_000 ], [ 2, "Build", 200_000 ] ])
        end

        it "takes no totals, amounts, positions, status, owner or author from the form" do
          other_lead = create(:lead)

          draft(lead, subtotal_cents: 1, tax_cents: 1, total_cents: 1, status: "sent", lead_id: other_lead.id,
                      client_organization_id: world.acme.id, created_by_id: world.staff_sam.id,
                      items: { "0" => { description: "Design", quantity: "1", unit_amount: "10", amount_cents: 99, position: 7,
                                        unit_amount_cents: 5 } })

          proposal = Proposal.last
          expect(proposal).to have_attributes(lead: lead, client_organization: nil, created_by: user, status: "draft",
                                              subtotal_cents: 1_000, tax_cents: 0, total_cents: 1_000)
          expect(proposal.proposal_items.sole).to have_attributes(amount_cents: 1_000, position: 1, unit_amount_cents: 1_000)
        end

        it "saves a milestone schedule, splitting the total with tax by percentage" do
          draft(lead, tax_rate_percent: "15", tax_label: "GST",
                      items: { "0" => { description: "Build", quantity: "1", unit_amount: "1000.00" } },
                      milestone_split: "percentage",
                      proposal_milestones_attributes: {
                        "0" => { title: "Deposit", percentage: "30", due_on: "2027-02-01", description: "On signing" },
                        "1" => { title: "", description: "", due_on: "", percentage: "", amount: "" },
                        "2" => { title: "Launch", percentage: "70", amount_cents: 1, percentage_bps: 9_999, position: 9 }
                      })

          proposal = Proposal.last
          expect(response).to redirect_to(admin_proposal_path(proposal))
          expect(proposal.total_cents).to eq(115_000)
          expect(proposal.proposal_milestones.map { [ it.position, it.title, it.percentage_bps, it.amount_cents, it.due_on ] })
            .to eq([ [ 1, "Deposit", 3_000, 34_500, Date.new(2027, 2, 1) ], [ 2, "Launch", 7_000, 80_500, nil ] ])
          expect(proposal.proposal_milestones.first.description).to eq("On signing")
        end

        it "shows what's wrong with the milestones, linked to each field, and keeps what was typed" do
          expect {
            draft(lead, items: { "0" => { description: "Build", quantity: "1", unit_amount: "1000.00" } },
                        proposal_milestones_attributes: { "0" => { title: "", percentage: "30" },
                                                          "1" => { title: "Launch", percentage: "40" },
                                                          "2" => { title: "Extra", percentage: "0" } })
          }.not_to change(Proposal, :count)

          expect(response).to have_http_status(:unprocessable_content)
          expect(summary).to include([ "Milestone 1: Title can't be blank", "#proposal_proposal_milestones_attributes_0_title" ],
                                     [ "Milestone 3: Percentage (%) must be a percentage from 0.01 to 100, with at most 2 decimal places",
                                       "#proposal_proposal_milestones_attributes_2_percentage" ])
          expect(summary.map(&:first)).not_to include(a_string_starting_with("Proposal milestones"), a_string_starting_with("Milestone percentages"))
          expect(value("proposal_proposal_milestones_attributes_2_percentage")).to eq("0")
          expect(html.at("main [data-milestones-target=section]")["hidden"]).to be_nil

          draft(lead, items: { "0" => { description: "Build", quantity: "1", unit_amount: "1000.00" } },
                      proposal_milestones_attributes: { "0" => { title: "Deposit", percentage: "30" },
                                                        "1" => { title: "Launch", percentage: "40" } })

          expect(summary).to include([ "Milestone percentages must add up to 100%. They add up to 70%.", "#proposal_milestone_split" ])
          expect(html.at("main [data-milestones-target=summary]").text.squish).to eq("Percentages add up to 70% (100% needed).")
          expect(html.css("main [data-milestones-target=list] [data-milestone-field=amountPreview]").map { it.text.squish })
            .to eq([ "NZD 300.00", "NZD 400.00" ])
          summary.filter_map(&:last).each { expect(html.at(it)).to be_present, "missing field #{it}" }
        end

        it "shows what's wrong, linked to each field, and keeps what was typed" do
          expect {
            draft(lead, title: "", tax_rate_percent: "15.255", tax_label: "GST",
                  items: { "0" => { description: "Design", quantity: "1", unit_amount: "10" },
                           "1" => { description: "", quantity: "1.005", unit_amount: "ten" } })
          }.not_to change(Proposal, :count)

          expect(response).to have_http_status(:unprocessable_content)
          expect(summary).to include([ "Title can't be blank", "#proposal_title" ],
                                     [ "Tax rate (%) must be a percentage from 0 to 100, with at most 2 decimal places", "#proposal_tax_rate_percent" ],
                                     [ "Line 2: Description can't be blank", "#proposal_proposal_items_attributes_1_description" ],
                                     [ "Line 2: Quantity can have at most 2 decimal places", "#proposal_proposal_items_attributes_1_quantity" ],
                                     [ "Line 2: Unit amount must be an amount like 1250.00", "#proposal_proposal_items_attributes_1_unit_amount" ])
          expect(summary.map(&:first)).not_to include(a_string_starting_with("Proposal items"))
          expect(value("proposal_tax_rate_percent")).to eq("15.255")
          expect(value("proposal_proposal_items_attributes_1_quantity")).to eq("1.005")
          expect(value("proposal_proposal_items_attributes_1_unit_amount")).to eq("ten")
          expect(html.at("#proposal_proposal_items_attributes_1_quantity")["aria-invalid"]).to eq("true")
          summary.filter_map(&:last).each { expect(html.at(it)).to be_present, "missing field #{it}" }
        end

        it "refuses a draft for an archived lead" do
          lead.archive!(by: user)

          expect { draft(lead) }.not_to change(Proposal, :count)

          expect(response).to have_http_status(:unprocessable_content)
          expect(summary.map(&:first)).to include("Restore this lead before drafting or editing its proposals.")
        end

        it "answers 404 for an unknown lead" do
          get new_admin_lead_proposal_path(SecureRandom.uuid)
          expect(response).to have_http_status(:not_found)

          draft(Lead.new(id: SecureRandom.uuid))
          expect(response).to have_http_status(:not_found)
        end
      end
    end
  end

  describe "staff who cannot manage leads" do
    it "are refused with 403, even on a lead assigned to them" do
      lead.assign(world.staff_sam, by: world.admin)
      sign_in_as(world.staff_sam)

      get new_admin_lead_proposal_path(lead)
      expect(response).to have_http_status(:forbidden)

      expect { draft(lead) }.not_to change(Proposal, :count)
      expect(response).to have_http_status(:forbidden)

      get new_admin_lead_proposal_path(SecureRandom.uuid)
      expect(response).to have_http_status(:forbidden)
    end
  end
end
