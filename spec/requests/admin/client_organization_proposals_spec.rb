require "rails_helper"

RSpec.describe "Admin client organisation proposals", type: :request do
  def html = Nokogiri::HTML(response.body)
  def titles = html.css("main table tbody tr th").map { it.text.squish }
  def value(id) = html.at("##{id}")&.[]("value")

  def draft(organization, **attributes)
    post admin_client_organization_proposals_path(organization), params: { proposal: {
      title: "Marketing site", recipient_name: "Robin Owner", recipient_email: "robin@acme.example.test",
      billing_model: "milestone", currency: "USD",
      proposal_items_attributes: { "0" => { description: "Design", quantity: "1", unit_amount: "980" } }, **attributes
    } }
  end

  def count_queries(path)
    queries = 0
    counter = ->(*, payload) { queries += 1 unless payload[:name].in?(%w[ SCHEMA TRANSACTION ]) || payload[:cached] }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get path }
    queries
  end

  let!(:organization) { create(:client_organization, name: "Acme Ltd", country: "NZ") }

  [ :admin, :staff_leads ].each do |person|
    context "as #{person}" do
      let!(:user) { world.public_send(person) }

      before { sign_in_as(user) }

      describe "the tab" do
        it "lists the organisation's proposals newest first, with a Draft proposal button" do
          create(:proposal, :for_organization, client_organization: organization, title: "First", updated_at: 2.days.ago)
          create(:proposal, :for_organization, client_organization: organization, title: "Second", updated_at: 1.day.ago)
          create(:proposal, :for_organization, title: "Another client's")
          create(:proposal, title: "A lead's")

          get admin_client_organization_proposals_path(organization)

          expect(response).to have_http_status(:ok)
          expect(titles).to eq([ "Second", "First" ])
          expect(html.at("nav[aria-label='Client sections'] [aria-current=page]").text).to eq("Proposals")
          expect(html.at("main a[href='#{new_admin_client_organization_proposal_path(organization)}']").text.squish).to eq("Draft proposal")
          expect(html.at("#app-sidebar nav a[aria-current=page]").text.squish).to eq("Clients")
        end

        it "shows an empty state, offering a draft unless the organisation is archived" do
          get admin_client_organization_proposals_path(organization)
          expect(html.at("main h2").text).to eq("No proposals yet")
          expect(html.at("main a[href='#{new_admin_client_organization_proposal_path(organization)}']")).to be_present

          organization.archive!
          get admin_client_organization_proposals_path(organization)
          expect(html.at("main a[href='#{new_admin_client_organization_proposal_path(organization)}']")).to be_nil
        end

        it "appears beside Profile and Contacts" do
          get admin_client_organization_path(organization)

          expect(html.css("nav[aria-label='Client sections'] a").map(&:text)).to eq([ "Profile", "Contacts", "Proposals" ])
        end

        it "runs the same number of queries however many proposals there are" do
          create(:proposal, :for_organization, client_organization: organization)
          baseline = count_queries(admin_client_organization_proposals_path(organization))

          create(:proposal, :for_organization, client_organization: organization)
          create(:proposal, :for_organization, client_organization: organization)

          expect(count_queries(admin_client_organization_proposals_path(organization))).to eq(baseline)
          expect(titles.size).to eq(3)
        end

        it "answers 404 for an unknown organisation" do
          get admin_client_organization_proposals_path(SecureRandom.uuid)

          expect(response).to have_http_status(:not_found)
        end
      end

      describe "drafting" do
        it "starts in the organisation's default currency with no recipient" do
          organization.update!(default_currency: "USD")

          get new_admin_client_organization_proposal_path(organization)

          expect(response).to have_http_status(:ok)
          expect(html.at("#proposal_currency option[selected]").text).to eq("USD")
          expect(value("proposal_recipient_name")).to be_nil
          expect(value("proposal_recipient_email")).to be_nil
          expect(html.at("main form")["action"]).to eq(admin_client_organization_proposals_path(organization))
        end

        it "saves the draft for the organisation" do
          expect { draft(organization) }.to change(Proposal, :count).by(1)

          proposal = Proposal.last
          expect(response).to redirect_to(admin_proposal_path(proposal))
          expect(proposal).to have_attributes(client_organization: organization, lead: nil, created_by: user, currency: "USD",
                                              billing_model: "milestone", total_cents: 98_000)
        end

        it "ignores an owner given in the form" do
          draft(organization, client_organization_id: world.globex.id, lead_id: create(:lead).id)

          expect(Proposal.last).to have_attributes(client_organization: organization, lead: nil)
        end

        it "shows what's wrong with an invalid draft" do
          expect { draft(organization, recipient_email: "nope") }.not_to change(Proposal, :count)

          expect(response).to have_http_status(:unprocessable_content)
          expect(html.css("[role=alert] li").map { it.text.squish }).to include("Recipient email is invalid")
        end

        it "sends an archived organisation back with the reason and refuses a draft" do
          organization.archive!

          get new_admin_client_organization_proposal_path(organization)
          expect(response).to redirect_to(admin_client_organization_proposals_path(organization))
          expect(flash[:alert]).to eq("Restore this client before drafting or editing its proposals.")

          expect { draft(organization) }.not_to change(Proposal, :count)
          expect(response).to have_http_status(:unprocessable_content)
        end

        it "answers 404 for an unknown organisation" do
          get new_admin_client_organization_proposal_path(SecureRandom.uuid)
          expect(response).to have_http_status(:not_found)

          draft(ClientOrganization.new(id: SecureRandom.uuid))
          expect(response).to have_http_status(:not_found)
        end
      end
    end
  end

  describe "staff who cannot manage leads" do
    before { sign_in_as(world.staff_sam) }

    it "are refused with 403 before any lookup" do
      get admin_client_organization_proposals_path(organization)
      expect(response).to have_http_status(:forbidden)

      get new_admin_client_organization_proposal_path(organization)
      expect(response).to have_http_status(:forbidden)

      expect { draft(organization) }.not_to change(Proposal, :count)
      expect(response).to have_http_status(:forbidden)

      get admin_client_organization_proposals_path(SecureRandom.uuid)
      expect(response).to have_http_status(:forbidden)
    end
  end
end
