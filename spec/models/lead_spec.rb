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

  describe "the admin lead list scopes" do
    it "orders newest first, then by id" do
      older = create(:lead, created_at: 2.days.ago)
      newer = create(:lead, created_at: 1.day.ago, source: "referral")

      expect(Lead.newest_first).to eq([ newer, older ])
    end

    it "searches name, email and company, ignoring case" do
      by_name = create(:lead, contact_name: "Priya Patel", email: "one@example.test", company_name: nil)
      by_email = create(:lead, contact_name: "Sam Smith", email: "priya.ops@example.test", company_name: "Other")
      by_company = create(:lead, contact_name: "Lee Wong", email: "two@example.test", company_name: "PRIYA Studio")
      create(:lead, contact_name: "Nobody", email: "three@example.test", company_name: "Elsewhere")

      expect(Lead.search("priya")).to contain_exactly(by_name, by_email, by_company)
    end

    it "matches % and _ literally" do
      percent = create(:lead, company_name: "100% Pure")
      underscore = create(:lead, company_name: "snake_case Ltd")
      create(:lead, company_name: "1000 Pure")
      create(:lead, company_name: "snakeXcase Ltd")

      expect(Lead.search("0%")).to eq([ percent ])
      expect(Lead.search("e_c")).to eq([ underscore ])
    end

    it "filters by whole days received in Auckland time, both ends included" do
      day = Date.new(2026, 12, 7)
      before = create(:lead, created_at: Time.zone.local(2026, 12, 6, 23, 59, 59))
      first = create(:lead, created_at: Time.zone.local(2026, 12, 7, 0, 0, 0))
      last = create(:lead, created_at: Time.zone.local(2026, 12, 7, 23, 59, 59))
      after = create(:lead, created_at: Time.zone.local(2026, 12, 8, 0, 0, 0))

      expect(Lead.received_from(day)).to contain_exactly(first, last, after)
      expect(Lead.received_until(day)).to contain_exactly(before, first, last)
      expect(Lead.received_from(day).received_until(day)).to contain_exactly(first, last)
    end
  end

  describe "stage changes" do
    let(:lead) { create(:lead, contact_name: "Priya Patel") }
    let(:actor) { world.staff_leads }

    it "moves the lead and records who moved it, from where to where, and when" do
      freeze_time do
        expect(lead.change_stage("contacted", by: actor)).to be(true)

        expect(lead.reload.stage).to eq("contacted")
        expect(lead.lead_activities.sole).to have_attributes(kind: "stage_change", actor: actor, occurred_at: Time.current,
                                                             metadata: { "from" => "new", "to" => "contacted" }, body: nil)
      end
    end

    it "changes nothing and records nothing when the lead is already in that stage" do
      expect { expect(lead.change_stage("new", by: actor)).to be(true) }.not_to change(LeadActivity, :count)
      expect(lead.reload.updated_at).to eq(lead.created_at)
    end

    it "needs a reason for Lost, and keeps it on the lead and in the timeline entry" do
      expect(lead.change_stage("lost", by: actor)).to be(false)
      expect(lead.errors.full_messages).to eq([ "Lost reason can't be blank" ])
      expect(lead.reload.stage).to eq("new")
      expect(LeadActivity.count).to eq(0)

      expect(lead.change_stage("lost", by: actor, lost_reason: "  Chose another agency. ")).to be(true)
      expect(lead.reload).to have_attributes(stage: "lost", lost_reason: "Chose another agency.")
      expect(lead.lead_activities.sole).to have_attributes(metadata: { "from" => "new", "to" => "lost" }, body: "Chose another agency.")
    end

    # Each attempt starts from a freshly loaded lead, as each request does: a
    # refused attempt keeps the values it was given, for the form to show again.
    it "limits the reason to 300 characters and removes NUL characters from it" do
      expect(lead.change_stage("lost", by: actor, lost_reason: "a" * 301)).to be(false)
      expect(lead.errors.full_messages).to eq([ "Lost reason is too long (maximum is 300 characters)" ])
      expect(lead.lost_reason).to eq("a" * 301)
      expect(lead.reload.change_stage("lost", by: actor, lost_reason: " \u0000 ")).to be(false)
      expect(lead.errors.full_messages).to eq([ "Lost reason can't be blank" ])

      expect(lead.reload.change_stage("lost", by: actor, lost_reason: "Chose\u0000 another")).to be(true)
      expect(lead.reload.lost_reason).to eq("Chose another")
      expect(create(:lead, :lost, lost_reason: "a" * 300)).to be_valid
    end

    it "clears the reason when the lead leaves Lost, keeping it in the earlier timeline entry" do
      lead.change_stage("lost", by: actor, lost_reason: "Went quiet")

      expect(lead.change_stage("negotiation", by: actor)).to be(true)

      expect(lead.reload).to have_attributes(stage: "negotiation", lost_reason: nil)
      expect(lead.activity_timeline.map { [ it.metadata, it.body ] }).to eq([
        [ { "from" => "lost", "to" => "negotiation" }, nil ], [ { "from" => "new", "to" => "lost" }, "Went quiet" ]
      ])
    end

    it "refuses an archived lead, changing nothing" do
      lead.archive!(by: actor)

      expect(lead.change_stage("contacted", by: actor)).to be(false)
      expect(lead.errors.full_messages).to eq([ "Restore this lead before changing its stage." ])
      expect(lead.reload.stage).to eq("new")
      expect(lead.lead_activities.where(kind: "stage_change")).to be_empty
    end

    it "refuses a reason on any other stage" do
      expect(errors_on(build(:lead, lost_reason: "No budget"), :lost_reason)).to eq([ "must be blank" ])
    end
  end

  describe "archiving" do
    let(:lead) { create(:lead) }
    let(:actor) { world.admin }

    it "archives and restores once each, recording both on the timeline" do
      freeze_time do
        lead.archive!(by: actor)
        expect(lead.reload.archived_at).to eq(Time.current)
        expect(lead).to be_archived
      end
      travel 1.hour
      expect { lead.archive!(by: actor) }.not_to change { [ lead.reload.archived_at, LeadActivity.count ] }

      lead.restore!(by: actor)
      expect(lead.reload.archived_at).to be_nil
      expect(lead).not_to be_archived
      expect { lead.restore!(by: actor) }.not_to change(LeadActivity, :count)

      expect(lead.activity_timeline.map { [ it.kind, it.metadata, it.actor ] }).to eq([
        [ "system", { "event" => "restored" }, actor ], [ "system", { "event" => "archived" }, actor ]
      ])
    end

    it "splits current and archived leads" do
      current = create(:lead)
      lead.archive!(by: actor)

      expect(Lead.current).to contain_exactly(current)
      expect(Lead.archived).to contain_exactly(lead)
    end
  end

  describe "database checks" do
    let(:lead) { create(:lead) }

    it "refuses a Lost lead without a reason" do
      expect { lead.update_columns(stage: "lost") }.to raise_error(ActiveRecord::StatementInvalid, /leads_lost_reason_check/)
    end

    it "refuses a reason on any other stage" do
      expect { lead.update_columns(lost_reason: "No budget") }.to raise_error(ActiveRecord::StatementInvalid, /leads_lost_reason_check/)
    end

    it "allows a Lost lead with a reason" do
      expect { lead.update_columns(stage: "lost", lost_reason: "No budget") }.not_to raise_error
    end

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
