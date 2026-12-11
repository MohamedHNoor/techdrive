require "rails_helper"

RSpec.describe "Admin enquiries", type: :request do
  def html = Nokogiri::HTML(response.body)
  def sidebar_labels = html.css("#app-sidebar a").map { it.text.squish }
  def rows = html.css("ul[aria-label='Enquiries'] > li")

  let(:service) { create(:service, name: "Business websites", status: "published") }

  [ :admin, :staff_leads ].each do |person|
    context "as #{person}" do
      before { sign_in_as(world.public_send(person)) }

      it "lists website enquiries newest first, with received time, name, company, service and country" do
        travel_to Time.zone.local(2026, 12, 6, 9, 15) do
          create(:lead, contact_name: "Older Enquiry", company_name: nil, country: "AU")
        end
        travel_to Time.zone.local(2026, 12, 7, 14, 30) do
          create(:lead, contact_name: "Newer Enquiry", company_name: "Harbour & Co.", service_choice: service.id, country: "NZ")
        end
        create(:lead, contact_name: "Referral Lead", source: "referral")

        get admin_enquiries_path

        expect(response).to have_http_status(:ok)
        expect(rows.map { it.at("a").text }).to eq([ "Newer Enquiry", "Older Enquiry" ])
        newer = rows.first
        expect(newer.at("a")["href"]).to eq(admin_enquiry_path(Lead.find_by!(contact_name: "Newer Enquiry")))
        expect(newer.at("time")["datetime"]).to eq("2026-12-07T14:30:00+13:00")
        expect(newer.css("dl > div").map { [ it.at("dt").text, it.at("dd").text.squish ] })
          .to eq([ [ "Received", "7 December 2026, 2:30 PM" ], [ "Company", "Harbour & Co." ],
                   [ "Service", "Business websites" ], [ "Country", "New Zealand" ] ])
        expect(rows.last.text.squish).to include("Not given", "Not sure yet", "Australia")
        expect(sidebar_labels).to include("Enquiries")
        expect(html.at("#app-sidebar a[aria-current='page']").text.squish).to eq("Enquiries")
      end

      it "shows every submitted field and the consent record, with the email as a mailto link" do
        lead = travel_to(Time.zone.local(2026, 12, 7, 14, 30)) do
          create(:lead, contact_name: "Jordan Lee", email: "jordan@example.test", company_name: "Harbour & Co.",
                        country: "GB", service_choice: service.id, timeline: "3_6_months",
                        description: "Line one\nLine two", submitted_ip: "203.0.113.7",
                        submitted_user_agent: "Mozilla/5.0 (Test)")
        end

        get admin_enquiry_path(lead)

        expect(response).to have_http_status(:ok)
        expect(html.at("main h1").text).to eq("Jordan Lee")
        fields = html.css("main dl > div").to_h { [ it.at("dt").text, it.at("dd") ] }
        expect(fields.transform_values { it.text.squish }).to eq(
          "Email" => "jordan@example.test", "Company" => "Harbour & Co.", "Country" => "United Kingdom",
          "Service" => "Business websites", "Timeline" => "In 3 to 6 months", "Project description" => "Line one Line two",
          "Consent given" => "7 December 2026, 2:30 PM", "Consent version" => Lead::CONSENT_VERSION,
          "IP address" => "203.0.113.7", "Browser (user agent)" => "Mozilla/5.0 (Test)")
        expect(fields["Email"].at("a")["href"]).to eq("mailto:jordan@example.test")
        expect(fields["Project description"].text).to eq("Line one\nLine two")
        expect(fields["Project description"]["class"]).to include("whitespace-pre-line")
        expect(html.at("main time")["datetime"]).to eq("2026-12-07T14:30:00+13:00")
      end

      it "offers no way to change or delete an enquiry" do
        lead = create(:lead)

        get admin_enquiry_path(lead)

        expect(html.css("main form")).to be_empty

        [ [ :patch, "/admin/enquiries/#{lead.id}" ], [ :delete, "/admin/enquiries/#{lead.id}" ],
          [ :get, "/admin/enquiries/#{lead.id}/edit" ] ].each do |verb, path|
          public_send(verb, path)
          expect(response).to have_http_status(:not_found), "#{verb} #{path}"
        end
        expect(Lead.find(lead.id)).to have_attributes(contact_name: lead.contact_name)
      end

      it "answers 404 for a lead that did not come from the website, or does not exist" do
        get admin_enquiry_path(create(:lead, source: "referral"))
        expect(response).to have_http_status(:not_found)

        get admin_enquiry_path(SecureRandom.uuid)
        expect(response).to have_http_status(:not_found)
      end

      it "shows an empty state with no enquiries" do
        create(:lead, source: "referral")

        get admin_enquiries_path

        expect(rows).to be_empty
        expect(html.at("main h2").text).to eq("No enquiries yet")
      end

      it "shows HTML in an enquiry as text" do
        lead = create(:lead, contact_name: "<b>Bold</b> Name", company_name: "<i>Co</i>",
                             description: "<script>alert(1)</script>\n<a href='https://evil.example'>link</a>")

        get admin_enquiries_path
        expect(response.body).not_to include("<b>Bold</b>", "<i>Co</i>")
        expect(rows.first.at("a").text).to eq("<b>Bold</b> Name")

        get admin_enquiry_path(lead)
        expect(response.body).not_to include("<script>alert(1)</script>", "<a href='https://evil.example'>")
        expect(html.css("main script, main b, main i")).to be_empty
        expect(html.css("main a[href='https://evil.example']")).to be_empty
        expect(html.at("main h1").text).to eq("<b>Bold</b> Name")
      end
    end
  end

  context "as staff who cannot manage leads" do
    before { sign_in_as(world.staff_sam) }

    it "see only the enquiries assigned to them, and 404 for any other" do
      mine = create(:lead, contact_name: "Assigned Enquiry", assigned_to: world.staff_sam)
      other = create(:lead, contact_name: "Someone Else's", assigned_to: world.staff_alex)
      create(:lead, contact_name: "Unassigned Enquiry")

      get admin_enquiries_path
      expect(response).to have_http_status(:ok)
      expect(rows.map { it.at("h2, h3, a").text.squish }).to eq([ "Assigned Enquiry" ])
      expect(sidebar_labels).to include("Enquiries")

      get admin_enquiry_path(mine)
      expect(response).to have_http_status(:ok)

      get admin_enquiry_path(other)
      expect(response).to have_http_status(:not_found)
    end

    it "are told when no enquiry is assigned to them" do
      create(:lead)

      get admin_enquiries_path

      expect(html.at("main h2").text).to eq("No enquiries assigned to you")
      expect(html.at("main").text).to include("Website enquiries appear here when someone assigns them to you.")
    end
  end

  it "refuses client users with 403" do
    sign_in_as(world.acme_owner)

    get admin_enquiries_path
    expect(response).to have_http_status(:forbidden)

    get admin_enquiry_path(create(:lead))
    expect(response).to have_http_status(:forbidden)
  end
end
