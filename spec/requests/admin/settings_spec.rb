require "rails_helper"

RSpec.describe "Admin settings", type: :request do
  def html = Nokogiri::HTML(response.body)

  let(:valid_params) do
    { site_setting: { agency_name: "Nodeva Digital", tagline: "Digital products that drive real business growth.",
                      contact_email: "hello@nodeva.example", phone: "+64 9 000 0000", address: "Auckland",
                      footer_text: "Made in Aotearoa", default_seo_title: "Nodeva Digital",
                      default_seo_description: "Web and app development", time_zone: "Pacific/Auckland",
                      social_link_linkedin: "https://www.linkedin.com/company/nodeva", social_link_x: "" } }
  end

  describe "the administrator" do
    before { sign_in_as(world.admin) }

    it "sees the form with the current values" do
      SiteSetting.instance.update!(tagline: "Old <b>tagline</b>")

      get admin_settings_path

      expect(response).to have_http_status(:ok)
      expect(html.at("#site_setting_tagline")["value"]).to eq("Old <b>tagline</b>")
      expect(html.at("label[for='site_setting_social_link_linkedin']").text).to eq("LinkedIn")
      expect(response.body).not_to include("<b>tagline</b>")
    end

    it "saves the settings and audits only the changed column names" do
      SiteSetting.instance

      expect { patch admin_settings_path, params: valid_params }.to change(AuditLog, :count).by(1)

      expect(response).to redirect_to(admin_settings_path)
      expect(flash[:notice]).to eq("Settings saved.")
      setting = SiteSetting.instance
      expect(setting.tagline).to eq("Digital products that drive real business growth.")
      expect(setting.social_links).to eq([ { "network" => "linkedin", "url" => "https://www.linkedin.com/company/nodeva" } ])

      audit = AuditLog.last
      expect(audit).to have_attributes(action: "settings.changed", actor: world.admin, auditable: setting)
      expect(audit.metadata["changed"]).to match_array(%w[ tagline contact_email phone address footer_text default_seo_title
                                                          default_seo_description social_links ])
      expect(audit.metadata.to_json).not_to include("hello@nodeva.example", "linkedin.com")
    end

    it "writes no audit row when nothing changed" do
      patch admin_settings_path, params: valid_params

      expect { patch admin_settings_path, params: valid_params }.not_to change(AuditLog, :count)
      expect(response).to redirect_to(admin_settings_path)
    end

    it "shows errors and saves nothing when a value is invalid" do
      SiteSetting.instance

      patch admin_settings_path, params: { site_setting: { agency_name: "", social_link_facebook: "http://facebook.test" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(html.at("[role=alert]").text).to include("Agency name can't be blank", "Facebook must be an https:// address")
      expect(html.at("#site_setting_social_link_facebook")["aria-invalid"]).to eq("true")
      expect(SiteSetting.instance.agency_name).to eq("Nodeva Digital")
      expect(AuditLog.where(action: "settings.changed")).to be_empty
    end

    it "ignores attributes that are not on the form" do
      setting = SiteSetting.instance

      patch admin_settings_path, params: { site_setting: { agency_name: "Nodeva", singleton: false, id: SecureRandom.uuid } }

      expect(setting.reload).to have_attributes(agency_name: "Nodeva", singleton: true)
    end
  end

  describe "staff" do
    it "are refused, even with every permission" do
      staff = create(:user, name: "Pat Powerful").tap do |user|
        create(:staff_membership, user: user, **User::STAFF_FLAGS.to_h { [ :"can_#{it}", true ] })
      end
      sign_in_as(staff)

      get admin_settings_path
      expect(response).to have_http_status(:forbidden)

      patch admin_settings_path, params: valid_params
      expect(response).to have_http_status(:forbidden)
      expect(SiteSetting.count).to eq(0)
    end
  end

  it "sends signed-out visitors to sign in" do
    get admin_settings_path
    expect(response).to redirect_to(login_path)
  end
end
