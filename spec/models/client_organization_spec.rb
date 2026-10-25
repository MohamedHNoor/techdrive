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
  end

  it "upcases the country" do
    expect(build(:client_organization, country: " nz ").country).to eq("NZ")
  end

  it "requires a two-letter country code" do
    expect(build(:client_organization, country: "NZL")).not_to be_valid
    expect(build(:client_organization, country: "")).not_to be_valid
  end

  it "requires a name" do
    expect(build(:client_organization, name: "")).not_to be_valid
  end

  it "defaults to active and validates the status" do
    expect(create(:client_organization)).to be_active
    expect(build(:client_organization, status: "deleted")).not_to be_valid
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
  end
end
