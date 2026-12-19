require "rails_helper"

RSpec::Matchers.define_negated_matcher :not_change, :change
RSpec::Matchers.define_negated_matcher :not_have_enqueued_mail, :have_enqueued_mail

RSpec.describe "Admin lead conversion", type: :request do
  def html = Nokogiri::HTML(response.body)

  let!(:lead) do
    create(:lead, :won, contact_name: "Aroha Ngata", email: "aroha@harbour.test", company_name: "Harbour Clinics", country: "NZ")
  end
  let(:fields) do
    { organization_choice: "new", organization_name: "Harbour Clinics", country: "NZ", client_organization_id: "",
      contact_name: "Aroha Ngata", contact_email: "aroha@harbour.test", role: "owner" }
  end

  def convert(record = lead, **changes) = post(admin_lead_conversion_path(record), params: { conversion: fields.merge(changes) })
  def nothing_converted = not_change { [ ClientOrganization.count, OrganizationMembership.count, lead.reload.converted_at ] }

  [ :admin, :staff_leads ].each do |person|
    context "as #{person}" do
      let!(:user) { world.public_send(person) }

      before { sign_in_as(user) }

      it "shows the form filled from the lead" do
        archived = create(:client_organization, :archived, name: "Old Harbour")
        world.globex
        world.acme

        get new_admin_lead_conversion_path(lead)

        expect(response).to have_http_status(:ok)
        expect(html.at("main h1").text).to eq("Convert Aroha Ngata to a client")
        expect(html.css("main nav[aria-label='Breadcrumb'] li").map { it.text.squish }).to eq([ "Leads", "Aroha Ngata", "Convert to client" ])
        form = html.at("main form")
        expect(form["action"]).to eq(admin_lead_conversion_path(lead))
        expect(form.css("input[name='conversion[organization_choice]']").to_h { [ it["value"], it["checked"].present? ] })
          .to eq("new" => true, "existing" => false)
        expect(form.at("#conversion_organization_name")["value"]).to eq("Harbour Clinics")
        expect(form.at("label[for='conversion_organization_name']").text.squish).to eq("Organisation name")
        expect(form.at("#conversion_country option[selected]")["value"]).to eq("NZ")
        expect(form.css("#conversion_client_organization_id option").map(&:text)).to eq([ "Choose an organisation", "Acme Ltd", "Globex Inc" ])
        expect(form.css("#conversion_client_organization_id option").map { it["value"] }).not_to include(archived.id)
        expect(form.at("#conversion_contact_name")["value"]).to eq("Aroha Ngata")
        expect(form.at("#conversion_contact_email")["value"]).to eq("aroha@harbour.test")
        expect(form.at("#conversion_role option[selected]")["value"]).to eq("owner")
        expect(form.at("fieldset[aria-describedby='conversion-contact-hint']")).to be_present
        expect(html.at("main a:contains('Cancel')")["href"]).to eq(admin_lead_path(lead))
        expect(html.at("#app-sidebar a[aria-current='page']").text.squish).to eq("Leads")
      end

      it "converts the lead into a new organisation and lands on it" do
        expect { convert }.to change(ClientOrganization, :count).by(1)
          .and have_enqueued_mail(InvitationMailer, :client_invitation).exactly(:once)

        organization = ClientOrganization.find_by!(name: "Harbour Clinics")
        expect(response).to redirect_to(admin_client_organization_path(organization))
        expect(response).to have_http_status(:see_other)
        expect(flash[:notice]).to eq("Converted Aroha Ngata into Harbour Clinics. Invitation sent to aroha@harbour.test.")
        expect(lead.reload).to have_attributes(stage: "won", client_organization: organization, converted_by: user)
      end
    end
  end

  context "as a lead manager" do
    before { sign_in_as(world.staff_leads) }

    it "links an existing organisation, saying when the person is already a contact" do
      contact = world.acme_collaborator

      expect { convert(organization_choice: "existing", client_organization_id: world.acme.id, contact_email: contact.email_address) }
        .to not_change(OrganizationMembership, :count).and not_have_enqueued_mail

      expect(response).to redirect_to(admin_client_organization_path(world.acme))
      expect(flash[:notice]).to eq("Converted Aroha Ngata into Acme Ltd. #{contact.name} is already a contact.")
    end

    it "says when someone with a client account is emailed access instead of an invitation" do
      contact = world.globex_owner

      convert(organization_choice: "existing", client_organization_id: world.acme.id, contact_email: contact.email_address)

      expect(flash[:notice]).to eq("Converted Aroha Ngata into Acme Ltd. #{contact.name} has been emailed that they can now see Acme Ltd.")
    end

    it "shows the form again with each error on its field, converting nothing" do
      expect { convert(organization_name: "", contact_email: "nope") }.to nothing_converted.and not_have_enqueued_mail

      expect(response).to have_http_status(:unprocessable_content)
      expect(html.css(".alert li").map { it.text.squish }).to contain_exactly("Organisation name can't be blank")
      expect(html.at("#conversion_organization_name")["aria-invalid"]).to eq("true")
      expect(html.at("#conversion_organization_name_error").text.squish).to eq("Organisation name can't be blank")
      expect(html.at("#conversion_contact_email")["value"]).to eq("nope")
    end

    it "shows a contact's error once the organisation is right" do
      expect { convert(contact_email: world.staff_alex.email_address) }.to nothing_converted

      expect(response).to have_http_status(:unprocessable_content)
      expect(html.at("#conversion_contact_email_error").text.squish).to eq("Contact email #{Clients::Invite::STAFF_MESSAGE}")
    end

    it "refuses an organisation picked from the list while New organisation is chosen, converting nothing" do
      acme = world.acme

      expect { convert(organization_choice: "new", client_organization_id: acme.id) }
        .to nothing_converted.and not_have_enqueued_mail

      expect(response).to have_http_status(:unprocessable_content)
      expect(html.at("input[name='conversion[organization_choice]'][value='new']")["checked"]).to be_present
      expect(html.at("#conversion_client_organization_id option[selected]")["value"]).to eq(world.acme.id)
      expect(html.at("#conversion_client_organization_id_error").text.squish)
        .to eq("Organisation must be left blank to create a new organisation. To link this one, choose Existing organisation")
      # The pick can still be cleared, as the error asks (F-59).
      expect(html.at("#conversion_client_organization_id option[value='']").text).to eq("Choose an organisation")
    end

    it "keeps the existing choice when an organisation is missing" do
      convert(organization_choice: "existing", client_organization_id: "")

      expect(response).to have_http_status(:unprocessable_content)
      expect(html.at("input[name='conversion[organization_choice]'][value='existing']")["checked"]).to be_present
      expect(html.at("#conversion_client_organization_id_error").text.squish).to eq("Organisation must be chosen")
    end

    it "says when the organisation chosen was archived after the form was opened" do
      organization = create(:client_organization, name: "Old Harbour")
      organization.update!(status: "archived", archived_at: Time.current)

      expect { convert(organization_choice: "existing", client_organization_id: organization.id) }.to nothing_converted

      expect(response).to have_http_status(:unprocessable_content)
      expect(html.at("#conversion_client_organization_id_error").text.squish).to eq("Organisation has been archived")
      # No other organisation is selected in its place: the browser shows the blank option, not the first one (F-59).
      expect(html.at("#conversion_client_organization_id option[value='']").text).to eq("Choose an organisation")
      expect(html.css("#conversion_client_organization_id option[selected]")).to be_empty
    end

    {
      "a lead that isn't Won" => [ -> { lead.update!(stage: "negotiation") }, "Only a Won lead can be converted." ],
      "an archived lead" => [ -> { lead.update!(archived_at: Time.current) }, "Restore this lead before converting it." ],
      "a converted lead" => [ -> { lead.update!(converted_at: Time.current, converted_by: world.admin, client_organization: world.acme) },
                              "This lead was already converted to Acme Ltd." ]
    }.each do |state, (setup, alert)|
      it "sends #{state} back to its page, converting nothing" do
        instance_exec(&setup)

        get new_admin_lead_conversion_path(lead)
        expect(response).to redirect_to(admin_lead_path(lead))
        expect(flash[:alert]).to eq(alert)

        expect { convert }.to not_change(ClientOrganization, :count).and not_have_enqueued_mail
        expect(response).to redirect_to(admin_lead_path(lead))
        expect(flash[:alert]).to eq(alert)
      end
    end

    it "explains a conversion that another request finished first" do
      world.acme
      allow_any_instance_of(Crm::LeadConversion).to receive(:call).and_wrap_original do |original, **kwargs|
        Lead.where(id: lead.id).update_all(converted_at: Time.current, converted_by_id: world.admin.id,
                                          client_organization_id: world.acme.id)
        original.call(**kwargs)
      end

      expect { convert }.not_to change(ClientOrganization, :count)
      expect(response).to redirect_to(admin_lead_path(lead))
      expect(flash[:alert]).to eq("This lead was already converted to Acme Ltd.")
    end

    it "shows HTML in names as text" do
      lead.update!(contact_name: "<script>alert(1)</script>")

      get new_admin_lead_conversion_path(lead)

      expect(response.body).not_to include("<script>alert(1)</script>")
      expect(html.at("main h1").text).to eq("Convert <script>alert(1)</script> to a client")
    end

    it "answers 404 for a lead that does not exist" do
      get new_admin_lead_conversion_path(SecureRandom.uuid)
      expect(response).to have_http_status(:not_found)

      post admin_lead_conversion_path(SecureRandom.uuid), params: { conversion: fields }
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "refusals" do
    it "refuses staff who can't manage leads with 403, even for a lead assigned to them" do
      lead.update_columns(assigned_to_id: world.staff_sam.id)
      sign_in_as(world.staff_sam)

      get new_admin_lead_conversion_path(lead)
      expect(response).to have_http_status(:forbidden)

      expect { convert }.to nothing_converted
      expect(response).to have_http_status(:forbidden)
    end

    it "refuses client users with 403, even for a lead that does not exist" do
      sign_in_as(world.acme_owner)

      expect { convert }.to nothing_converted
      expect(response).to have_http_status(:forbidden)

      get new_admin_lead_conversion_path(SecureRandom.uuid)
      expect(response).to have_http_status(:forbidden)
    end

    it "sends signed-out visitors to sign in" do
      get new_admin_lead_conversion_path(lead)

      expect(response).to redirect_to(login_path)
    end
  end
end
