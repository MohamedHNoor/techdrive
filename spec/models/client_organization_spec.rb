require "rails_helper"

RSpec.describe ClientOrganization do
  describe "default currency" do
    it "is NZD for New Zealand" do
      expect(create(:client_organization, country: "NZ").default_currency).to eq("NZD")
    end

    it "is USD for any other country" do
      expect(create(:client_organization, country: "US").default_currency).to eq("USD")
      expect(create(:client_organization, country: "AU").default_currency).to eq("USD")
    end

    it "keeps a currency set explicitly" do
      expect(create(:client_organization, country: "US", default_currency: "NZD").default_currency).to eq("NZD")
    end

    it "rejects a currency outside NZD and USD" do
      expect(build(:client_organization, default_currency: "EUR")).not_to be_valid
    end

    it "stays blank when a new organisation is refused, so the form can still leave it to the country" do
      organization = build(:client_organization, name: "", country: "NZ")

      expect(organization.save).to be(false)
      expect(organization.default_currency).to be_nil
    end

    it "reports only the missing country, not the currency, when both are left blank" do
      organization = build(:client_organization, country: "")

      expect(organization).not_to be_valid
      expect(organization.errors.attribute_names).to eq([ :country ])
    end

    it "is still required on an existing organisation" do
      organization = create(:client_organization)
      organization.default_currency = ""

      expect(organization).not_to be_valid
      expect(organization.errors[:default_currency]).to eq([ "is not included in the list" ])
    end
  end

  it "upcases the country" do
    expect(build(:client_organization, country: " nz ").country).to eq("NZ")
  end

  it "requires a two-letter country code" do
    expect(build(:client_organization, country: "NZL")).not_to be_valid
    expect(build(:client_organization, country: "")).not_to be_valid
  end

  it "requires a country from the list" do
    organization = build(:client_organization, country: "XX")

    expect(organization).not_to be_valid
    expect(organization.errors[:country]).to eq([ "must be chosen from the list" ])
    expect(build(:client_organization, country: "GB").country_name).to eq("United Kingdom")
  end

  it "requires a name of at most 150 characters" do
    expect(build(:client_organization, name: "")).not_to be_valid
    expect(build(:client_organization, name: "x" * 151)).not_to be_valid
    expect(build(:client_organization, name: "x" * 150)).to be_valid
  end

  it "defaults to active and validates the status" do
    expect(create(:client_organization)).to be_active
    expect(build(:client_organization, status: "deleted")).not_to be_valid
  end

  describe "details" do
    it "strips the name and downcases the billing email" do
      organization = build(:client_organization, name: "  Harbour & Co.  ", billing_email: " Accounts@Harbour.Example ")

      expect(organization).to have_attributes(name: "Harbour & Co.", billing_email: "accounts@harbour.example")
    end

    it "stores blank optional details as nil and strips the rest" do
      organization = create(:client_organization, billing_email: "  ", phone: " +64 9 555 0100 ", address_line1: "",
        address_line2: " ", city: " Auckland ", region: "", postal_code: " 1010 ", tax_identifier: "", notes: " \n ")

      expect(organization.reload).to have_attributes(billing_email: nil, phone: "+64 9 555 0100", address_line1: nil,
        address_line2: nil, city: "Auckland", region: nil, postal_code: "1010", tax_identifier: nil, notes: nil)
    end

    it "checks the billing email's format and length" do
      expect(build(:client_organization, billing_email: "not an email")).not_to be_valid
      expect(build(:client_organization, billing_email: "#{"a" * 244}@example.test")).not_to be_valid
      expect(build(:client_organization, billing_email: "accounts@harbour.example")).to be_valid
    end

    it "keeps notes to 5,000 characters, with their line breaks" do
      expect(build(:client_organization, notes: "x" * 5_001)).not_to be_valid
      expect(create(:client_organization, notes: "Line one\nLine two").notes).to eq("Line one\nLine two")
    end
  end

  describe "archiving" do
    it "archives once, recording when" do
      organization = create(:client_organization)

      freeze_time do
        expect(organization.archive!).to be(true)
        expect(organization.reload).to have_attributes(status: "archived", archived_at: Time.current)
      end

      travel 1.day
      expect { expect(organization.archive!).to be(true) }.not_to change { organization.reload.archived_at }
    end

    it "restores once, back to active" do
      organization = create(:client_organization, :archived)

      expect(organization.restore!).to be(true)
      expect(organization.reload).to have_attributes(status: "active", archived_at: nil)
      expect { expect(organization.restore!).to be(true) }.not_to change { organization.reload.updated_at }
    end

    it "leaves an inactive organisation alone when restoring" do
      organization = create(:client_organization, status: "inactive")

      organization.restore!

      expect(organization.reload).to be_inactive
    end

    it "refuses a status that disagrees with the archive date" do
      forged = build(:client_organization, status: "archived")
      expect(forged).not_to be_valid
      expect(forged.errors[:status]).to eq([ "is changed with Archive and Restore" ])

      archived = create(:client_organization, :archived)
      archived.status = "active"
      expect(archived).not_to be_valid
      expect(archived.errors[:status]).to eq([ "is changed with Archive and Restore" ])
    end

    it "lists current organisations by name, ignoring case" do
      zeta = create(:client_organization, name: "zeta Ltd")
      alpha = create(:client_organization, name: "Alpha Ltd", status: "inactive")
      create(:client_organization, :archived, name: "Archived Ltd")

      expect(described_class.current.name_order).to eq([ alpha, zeta ])
    end
  end

  describe "database constraints" do
    let(:organization) { create(:client_organization) }

    it "rejects a lowercase country" do
      # Raw SQL, because Active Record applies `normalizes` even in update_all.
      lowercase_country = ActiveRecord::Base.sanitize_sql([ "UPDATE client_organizations SET country = 'nz' WHERE id = ?", organization.id ])

      expect { ActiveRecord::Base.connection.execute(lowercase_country) }
        .to raise_error(ActiveRecord::StatementInvalid, /country_check/)
    end

    it "rejects another currency" do
      expect { organization.update_column(:default_currency, "EUR") }.to raise_error(ActiveRecord::StatementInvalid, /currency_check/)
    end

    it "rejects another status" do
      expect { organization.update_column(:status, "deleted") }.to raise_error(ActiveRecord::StatementInvalid, /status_check/)
    end

    it "rejects an archived status without its date" do
      expect { organization.update_columns(status: "archived") }.to raise_error(ActiveRecord::StatementInvalid, /archived_check/)
    end

    it "rejects an archive date without the archived status" do
      expect { organization.update_columns(archived_at: Time.current) }.to raise_error(ActiveRecord::StatementInvalid, /archived_check/)
    end
  end
end
