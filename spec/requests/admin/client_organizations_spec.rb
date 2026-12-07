require "rails_helper"

RSpec.describe "Admin client organisations", type: :request do
  def html = Nokogiri::HTML(response.body)
  def table_rows = html.css("main table tbody tr")
  def table_names = table_rows.map { it.at("th[scope=row]").text.squish }
  def fields = html.css("main dl > div").to_h { [ it.at("dt").text, it.at("dd") ] }

  [ :admin, :staff_leads ].each do |person|
    context "as #{person}" do
      before { sign_in_as(world.public_send(person)) }

      describe "the list" do
        it "shows current organisations by name, ignoring case, with country, currency, status and active contacts" do
          create(:client_organization, name: "zeta Studio", country: "US")
          alpha = create(:client_organization, name: "Alpha Ltd", country: "NZ", status: "inactive")
          create(:client_organization, :archived, name: "Archived Ltd")
          create(:organization_membership, client_organization: alpha, role: "owner")
          create(:organization_membership, client_organization: alpha)
          create(:organization_membership, client_organization: alpha, deactivated_at: Time.current)

          get admin_client_organizations_path

          expect(response).to have_http_status(:ok)
          expect(html.at("main h1").text).to eq("Clients")
          expect(html.at("main table caption").text).to eq("Current clients")
          expect(table_names).to eq([ "Alpha Ltd", "zeta Studio" ])
          expect(table_rows.first.css("td").map { it.text.squish }).to eq([ "New Zealand", "NZD", "Inactive", "2" ])
          expect(table_rows.last.css("td").map { it.text.squish }).to eq([ "United States", "USD", "Active", "0" ])
          expect(table_rows.first.at("a")["href"]).to eq(admin_client_organization_path(alpha))
          expect(html.css("main ul[aria-label='Current clients'] > li").size).to eq(2)
          expect(html.at("nav[aria-label='Client lists'] [aria-current=page]").text).to eq("Current")
          expect(html.at("#app-sidebar nav a[aria-current=page]").text.squish).to eq("Clients")
        end

        it "shows archived organisations only on the Archived tab" do
          create(:client_organization, name: "Current Ltd")
          create(:client_organization, :archived, name: "Archived Ltd")

          get admin_client_organizations_path(status: "archived")

          expect(table_names).to eq([ "Archived Ltd" ])
          expect(html.at("main table caption").text).to eq("Archived clients")
          expect(html.at("nav[aria-label='Client lists'] [aria-current=page]").text).to eq("Archived")
          expect(table_rows.first.css("td")[2].text.squish).to eq("Archived")

          get admin_client_organizations_path(status: "anything")
          expect(table_names).to eq([ "Current Ltd" ])
        end

        it "shows an empty state on each tab" do
          get admin_client_organizations_path
          expect(html.at("main table")).to be_nil
          expect(html.at("main h2").text).to eq("No clients yet")

          get admin_client_organizations_path(status: "archived")
          expect(html.at("main h2").text).to eq("No archived clients")
        end

        it "shows names as text" do
          create(:client_organization, name: "<b>Bold</b> Ltd")

          get admin_client_organizations_path

          expect(response.body).not_to include("<b>Bold</b>")
          expect(table_names).to eq([ "<b>Bold</b> Ltd" ])
        end
      end

      describe "the overview" do
        it "shows every detail, with the billing email as a mailto link and the notes as text with their line breaks" do
          organization = create(:client_organization, name: "Harbour & Co.", country: "NZ", billing_email: "accounts@harbour.example",
            phone: "+64 9 555 0100", address_line1: "1 Quay Street", address_line2: "Level 2", city: "Auckland",
            region: "Auckland", postal_code: "1010", tax_identifier: "NZBN 9429000000000",
            notes: "<script>alert(1)</script>\nPays on the 20th")

          get admin_client_organization_path(organization)

          expect(response).to have_http_status(:ok)
          expect(html.at("main h1").text).to eq("Harbour & Co.")
          expect(html.at("main h1 + .badge").text).to eq("Active")
          expect(fields.transform_values { it.text.squish }).to eq(
            "Country" => "New Zealand", "Default currency" => "NZD", "Billing email" => "accounts@harbour.example",
            "Phone" => "+64 9 555 0100", "Address" => "1 Quay StreetLevel 2AucklandAuckland1010",
            "Tax identifier" => "NZBN 9429000000000", "Internal notes" => "<script>alert(1)</script> Pays on the 20th")
          expect(fields["Billing email"].at("a")["href"]).to eq("mailto:accounts@harbour.example")
          expect(fields["Address"].css("br").size).to eq(4)
          expect(fields["Internal notes"].text).to eq("<script>alert(1)</script>\nPays on the 20th")
          expect(fields["Internal notes"]["class"]).to include("whitespace-pre-line")
          expect(html.css("main script")).to be_empty
          expect(html.at("nav[aria-label='Client sections'] [aria-current=page]").text).to eq("Profile")
          expect(html.at("nav[aria-label=Breadcrumb]").text.squish).to eq("Clients Harbour & Co.")
        end

        it "says Not given for blank details and shows when an archived organisation was archived" do
          organization = travel_to(Time.zone.local(2026, 12, 7, 9, 30)) { create(:client_organization, :archived) }

          get admin_client_organization_path(organization)

          details = fields.transform_values { it.text.squish }
          expect(details.values_at("Billing email", "Phone", "Address", "Tax identifier", "Internal notes")).to all(eq("Not given"))
          expect(details["Archived"]).to eq("7 December 2026, 9:30 AM")
          expect(html.at("main h1 + .badge").text).to eq("Archived")
        end

        it "answers 404 for an organisation that does not exist" do
          get admin_client_organization_path(SecureRandom.uuid)

          expect(response).to have_http_status(:not_found)
        end

        it "offers Edit and Archive, or Restore once archived" do
          organization = create(:client_organization, name: "Harbour & Co.")

          get admin_client_organization_path(organization)
          expect(html.at("main a[href='#{edit_admin_client_organization_path(organization)}']").text.squish).to eq("Edit")
          archive = html.at("main form[action='#{admin_client_organization_archive_path(organization)}']")
          expect(archive.at("button").text.squish).to eq("Archive")
          expect(archive["data-turbo-confirm"])
            .to eq("Archive Harbour & Co.? It moves to the archived list. Its contacts can still sign in to the portal.")

          organization.archive!
          get admin_client_organization_path(organization)
          restore = html.at("main form[action='#{admin_client_organization_archive_path(organization)}']")
          expect(restore.at("button").text.squish).to eq("Restore")
          expect(restore.at("input[name=_method]")["value"]).to eq("delete")
        end
      end

      describe "adding" do
        let(:details) do
          { name: " Harbour & Co. ", country: "NZ", default_currency: "", billing_email: "Accounts@Harbour.Example",
            phone: "+64 9 555 0100", address_line1: "1 Quay Street", address_line2: "", city: "Auckland", region: "",
            postal_code: "1010", tax_identifier: "NZBN 9429000000000", notes: "Pays on the 20th" }
        end

        it "shows the form with every field, the currency left to the country and no status" do
          get new_admin_client_organization_path

          expect(response).to have_http_status(:ok)
          labels = html.css("main form label").map { it.text.squish }
          expect(labels).to include("Organisation name", "Country", "Default currency", "Billing email", "Phone", "Address line 1",
            "Address line 2", "City", "Region", "Postcode", "Tax identifier", "Internal notes")
          expect(labels).not_to include("Status")
          expect(html.css("select#client_organization_default_currency option").map(&:text)).to eq([ "Based on country", "NZD", "USD" ])
          expect(html.at("main form button[type=submit]").text.squish).to eq("Add client")
        end

        it "adds the organisation, active, with the currency from its country, and opens its overview" do
          expect { post admin_client_organizations_path, params: { client_organization: details } }.to change(ClientOrganization, :count).by(1)

          organization = ClientOrganization.last
          expect(response).to redirect_to(admin_client_organization_path(organization))
          expect(flash[:notice]).to eq("Added Harbour & Co..")
          expect(organization).to have_attributes(name: "Harbour & Co.", country: "NZ", default_currency: "NZD", status: "active",
            billing_email: "accounts@harbour.example", address_line2: nil, region: nil, archived_at: nil)
        end

        it "keeps a chosen currency" do
          post admin_client_organizations_path, params: { client_organization: details.merge(country: "NZ", default_currency: "USD") }

          expect(ClientOrganization.last.default_currency).to eq("USD")
        end

        it "returns the form with its answers and an error summary when details are invalid" do
          expect {
            post admin_client_organizations_path, params: { client_organization: details.merge(name: "", country: "XX", billing_email: "nope") }
          }.not_to change(ClientOrganization, :count)

          expect(response).to have_http_status(:unprocessable_content)
          summary = html.at("main [role=alert]")
          expect(summary.css("a").map(&:text)).to include("Name can't be blank", "Country must be chosen from the list",
            "Billing email is invalid")
          expect(html.at("input#client_organization_billing_email")["value"]).to eq("nope")
          expect(html.at("input#client_organization_phone")["value"]).to eq("+64 9 555 0100")
          # No currency is selected, so the browser keeps showing the first option, "Based on country" (F-36).
          currency = html.at("select#client_organization_default_currency")
          expect(currency.at("option").text).to eq("Based on country")
          expect(currency.css("option[selected]")).to be_empty
        end

        it "ignores a status or archive date sent with a new organisation" do
          post admin_client_organizations_path,
            params: { client_organization: details.merge(status: "archived", archived_at: 1.day.ago.iso8601) }

          expect(ClientOrganization.last).to have_attributes(status: "active", archived_at: nil)
        end
      end

      describe "editing" do
        let(:organization) { create(:client_organization, name: "Harbour & Co.", country: "NZ") }

        it "shows the form with the saved details and the status" do
          get edit_admin_client_organization_path(organization)

          expect(response).to have_http_status(:ok)
          expect(html.at("main h1").text).to eq("Edit Harbour & Co.")
          expect(html.at("input#client_organization_name")["value"]).to eq("Harbour & Co.")
          expect(html.css("select#client_organization_status option").map(&:text)).to eq([ "Active", "Inactive" ])
          expect(html.css("select#client_organization_default_currency option").map(&:text)).to eq([ "NZD", "USD" ])
          expect(html.at("main form button[type=submit]").text.squish).to eq("Save changes")
        end

        it "saves the details and the status" do
          patch admin_client_organization_path(organization),
            params: { client_organization: { phone: "+64 9 555 0199", status: "inactive", default_currency: "USD", notes: "" } }

          expect(response).to redirect_to(admin_client_organization_path(organization))
          expect(flash[:notice]).to eq("Saved Harbour & Co..")
          expect(organization.reload).to have_attributes(phone: "+64 9 555 0199", status: "inactive", default_currency: "USD", notes: nil)
        end

        it "returns the form under the saved name when the new details are invalid" do
          patch admin_client_organization_path(organization), params: { client_organization: { name: "" } }

          expect(response).to have_http_status(:unprocessable_content)
          expect(html.at("main h1").text).to eq("Edit Harbour & Co.")
          expect(html.at("main [role=alert]").text).to include("Name can't be blank")
          expect(organization.reload.name).to eq("Harbour & Co.")
        end

        it "refuses to archive through the form" do
          patch admin_client_organization_path(organization), params: { client_organization: { status: "archived" } }

          expect(response).to have_http_status(:unprocessable_content)
          expect(html.at("main [role=alert]").text).to include("Status is changed with Archive and Restore")
          expect(organization.reload).to have_attributes(status: "active", archived_at: nil)
        end

        it "offers no status for an archived organisation and refuses to restore it through the form" do
          organization.archive!

          get edit_admin_client_organization_path(organization)
          expect(html.at("select#client_organization_status")).to be_nil

          patch admin_client_organization_path(organization), params: { client_organization: { status: "active", phone: "123" } }
          expect(response).to have_http_status(:unprocessable_content)
          expect(organization.reload).to have_attributes(status: "archived", phone: nil)

          patch admin_client_organization_path(organization), params: { client_organization: { phone: "123" } }
          expect(organization.reload).to have_attributes(status: "archived", phone: "123")
        end

        it "answers 404 for an organisation that does not exist" do
          get edit_admin_client_organization_path(SecureRandom.uuid)
          expect(response).to have_http_status(:not_found)

          patch admin_client_organization_path(SecureRandom.uuid), params: { client_organization: { name: "x" } }
          expect(response).to have_http_status(:not_found)
        end
      end
    end
  end

  context "as staff who cannot manage leads" do
    before { sign_in_as(world.staff_sam) }

    it "are refused the list and every organisation with 403, even one that does not exist" do
      get admin_client_organizations_path
      expect(response).to have_http_status(:forbidden)

      get admin_client_organization_path(create(:client_organization))
      expect(response).to have_http_status(:forbidden)

      get admin_client_organization_path(SecureRandom.uuid)
      expect(response).to have_http_status(:forbidden)
    end

    it "are refused adding and editing with 403, and nothing changes" do
      organization = create(:client_organization, name: "Harbour & Co.")

      get new_admin_client_organization_path
      expect(response).to have_http_status(:forbidden)

      expect { post admin_client_organizations_path, params: { client_organization: { name: "New Ltd", country: "NZ" } } }
        .not_to change(ClientOrganization, :count)
      expect(response).to have_http_status(:forbidden)

      get edit_admin_client_organization_path(organization)
      expect(response).to have_http_status(:forbidden)

      patch admin_client_organization_path(organization), params: { client_organization: { name: "Renamed" } }
      expect(response).to have_http_status(:forbidden)
      expect(organization.reload.name).to eq("Harbour & Co.")
    end

    it "see no Clients link" do
      get admin_root_path

      expect(html.css("#app-sidebar a").map { it.text.squish }).not_to include("Clients")
    end
  end
end
