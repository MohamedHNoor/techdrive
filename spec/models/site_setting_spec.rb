require "rails_helper"

RSpec.describe SiteSetting do
  subject(:setting) { described_class.instance }

  describe ".instance" do
    it "creates the one row on first use and returns it afterwards" do
      expect { described_class.instance }.to change(described_class, :count).from(0).to(1)
      expect(described_class.instance).to eq(setting)
      expect(setting.agency_name).to eq("TechDrive")
      expect(setting.time_zone).to eq("Pacific/Auckland")
      expect(setting.social_links).to eq([])
    end

    it "refuses a second row at the database" do
      setting

      expect { described_class.new(agency_name: "Copy").save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
      expect { described_class.connection.execute("INSERT INTO site_settings (singleton, agency_name, created_at, updated_at) VALUES (false, 'x', now(), now())") }
        .to raise_error(ActiveRecord::StatementInvalid, /site_settings_singleton_check/)
    end

    it "reads the winning row when a racing insert loses" do
      winner = described_class.create!(agency_name: "Winner")
      allow(described_class).to receive(:find_by).and_return(nil, winner)

      expect(described_class.instance).to eq(winner)
    end
  end

  describe "validations" do
    it "requires an agency name" do
      setting.agency_name = " "
      expect(setting).not_to be_valid
      expect(setting.errors[:agency_name]).to include("can't be blank")
    end

    it "limits lengths" do
      setting.assign_attributes(phone: "a" * 256, address: "a" * 2_001)

      expect(setting).not_to be_valid
      expect(setting.errors.attribute_names).to include(:phone, :address)
    end

    it "no longer has the retired tagline and footer text" do
      expect(described_class.column_names).not_to include("tagline", "footer_text")
    end

    it "checks and normalizes the contact email" do
      setting.contact_email = "  Hello@TechDrive.Example "
      expect(setting.contact_email).to eq("hello@techdrive.example")
      expect(setting).to be_valid

      setting.contact_email = "not an email"
      expect(setting).not_to be_valid
    end

    it "accepts only known time zones" do
      setting.time_zone = "Mars/Olympus"
      expect(setting).not_to be_valid
    end
  end

  describe "social links" do
    it "stores one link per filled network in network order and drops blanks" do
      setting.social_link_github = "https://github.com/techdrive"
      setting.social_link_linkedin = " https://www.linkedin.com/company/techdrive "
      setting.social_link_x = ""
      setting.save!

      expect(setting.reload.social_links).to eq([
        { "network" => "linkedin", "url" => "https://www.linkedin.com/company/techdrive" },
        { "network" => "github", "url" => "https://github.com/techdrive" }
      ])
      expect(setting.social_link_github).to eq("https://github.com/techdrive")
      expect(setting.social_link_facebook).to be_nil
    end

    it "removes a link when its field is cleared" do
      setting.update!(social_link_linkedin: "https://www.linkedin.com/company/techdrive")
      setting.update!(social_link_linkedin: "")

      expect(setting.reload.social_links).to eq([])
    end

    it "requires https addresses with a host" do
      [ "http://example.test", "javascript:alert(1)", "https://", "example.test", "https://#{"a" * 250}.test" ].each do |url|
        setting.social_link_facebook = url
        expect(setting).not_to be_valid, url
        expect(setting.errors[:social_link_facebook]).to include("must be an https:// address")
      end
    end

    it "refuses stored data in another shape, an unknown network or a repeated one" do
      [ { "network" => "linkedin" }, [ { "network" => "myspace", "url" => "https://myspace.test" } ],
        [ { "network" => "x", "url" => "https://x.test/a" }, { "network" => "x", "url" => "https://x.test/b" } ] ].each do |links|
        setting.social_links = links
        expect(setting).not_to be_valid, links.inspect
        expect(setting.errors[:social_links]).to be_present
      end
    end

    it "labels each field with the network's name" do
      expect(described_class.human_attribute_name(:social_link_youtube)).to eq("YouTube")
      expect(described_class.human_attribute_name(:agency_name)).to eq("Agency name")
    end
  end
end
