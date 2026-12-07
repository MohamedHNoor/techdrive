require "rails_helper"

RSpec.describe Lead do
  def errors_on(lead, attribute) = lead.tap(&:validate).errors[attribute]

  let(:service) { create(:service, name: "Business websites", status: "published") }

  describe "a website enquiry" do
    it "is stored with its consent and a new stage" do
      freeze_time do
        lead = create(:lead, service_choice: service.id)

        expect(lead.reload).to have_attributes(stage: "new", source: "website", service: service,
          service_label: "Business websites", consent_given_at: Time.current, consent_version: Lead::CONSENT_VERSION)
      end
    end

    it "records 'Not sure yet' without a service" do
      lead = create(:lead, service_choice: Lead::NOT_SURE)

      expect(lead).to have_attributes(service: nil, service_label: "Not sure yet")
    end

    it "normalises the answers" do
      lead = build(:lead, contact_name: "  Jordan Lee ", email: " Jordan@Example.TEST ", company_name: "  ",
        country: " nz ", description: "  A booking system.  ")

      expect(lead).to have_attributes(contact_name: "Jordan Lee", email: "jordan@example.test", company_name: nil,
        country: "NZ", description: "A booking system.")
    end

    it "requires every answer except the company" do
      lead = Lead.new(source: "website")

      expect(lead).not_to be_valid
      expect(lead.errors.full_messages).to contain_exactly(
        "Name can't be blank", "Email can't be blank", "Country can't be blank", "Service can't be blank",
        "Timeline can't be blank", "Project description can't be blank", "Consent is needed so we can reply")
      expect(build(:lead, company_name: nil)).to be_valid
    end

    it "limits the length of each answer" do
      lead = build(:lead, contact_name: "a" * 101, email: "#{"a" * 250}@example.test", company_name: "a" * 151,
        description: "a" * 5_001)

      expect(lead).not_to be_valid
      expect(lead.errors.attribute_names).to contain_exactly(:contact_name, :email, :company_name, :description)
      expect(build(:lead, contact_name: "a" * 100, company_name: "a" * 150, description: "a" * 5_000)).to be_valid
    end

    it "refuses an invalid email address, country or timeline" do
      expect(errors_on(build(:lead, email: "not an email"), :email)).to include("is invalid")
      expect(errors_on(build(:lead, country: "XX"), :country)).to include("must be chosen from the list")
      expect(errors_on(build(:lead, timeline: "someday"), :timeline)).to include("is not included in the list")
    end

    it "refuses a service that is not offered" do
      draft = create(:service, status: "draft")

      [ draft.id, SecureRandom.uuid, "not-a-uuid" ].each do |choice|
        lead = build(:lead, service_choice: choice)
        expect(errors_on(lead, :service_choice)).to eq([ "must be chosen from the list" ]), choice
      end
    end

    it "needs consent" do
      [ false, nil ].each do |consent|
        lead = build(:lead, consent:)
        expect(errors_on(lead, :consent)).to eq([ "is needed so we can reply" ])
      end
    end

    it "can be updated later without the form-only answers, but not lose its consent" do
      lead = Lead.find(create(:lead).id)

      expect(lead.update(stage: "contacted")).to be(true)
      expect(lead.update(consent_given_at: nil)).to be(false)
      expect(lead.errors.full_messages).to eq([ "Consent given at can't be blank" ])
    end
  end

  it "keeps the service's name when the service is deleted" do
    lead = create(:lead, service_choice: service.id)

    service.destroy!

    expect(lead.reload).to have_attributes(service_id: nil, service_label: "Business websites")
  end

  it "names the timeline and the country" do
    lead = build(:lead, timeline: "asap", country: "GB")

    expect([ lead.timeline_label, lead.country_name ]).to eq([ "As soon as possible", "United Kingdom" ])
  end

  it "lists website enquiries, newest first" do
    older = create(:lead, created_at: 2.days.ago)
    newer = create(:lead, created_at: 1.day.ago)
    referral = create(:lead, source: "referral")

    expect(Lead.enquiries).to eq([ newer, older ])
    expect(Lead.enquiries).not_to include(referral)
  end

  describe "database checks" do
    let(:lead) { create(:lead) }

    {
      country: "N1", timeline: "someday", source: "advert", stage: "archived"
    }.each do |column, value|
      it "refuses a #{column} of #{value.inspect}" do
        expect { lead.update_columns(column => value) }.to raise_error(ActiveRecord::StatementInvalid, /leads_#{column}_check/)
      end
    end

    %i[ consent_given_at consent_version ].each do |column|
      it "refuses a website lead without #{column}" do
        expect { lead.update_columns(column => nil) }.to raise_error(ActiveRecord::StatementInvalid, /leads_website_consent_check/)
      end
    end

    it "allows a lead from another source without consent" do
      lead.update_columns(source: "referral")

      expect { lead.update_columns(consent_given_at: nil, consent_version: nil) }.not_to raise_error
    end
  end
end
