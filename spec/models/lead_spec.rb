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

  describe "assignment" do
    let(:lead) { create(:lead, contact_name: "Priya Patel") }
    let(:actor) { world.staff_leads }

    def entries = lead.activity_timeline.map { [ it.kind, it.actor, it.metadata ] }

    it "assigns, reassigns and unassigns, recording each change with both names" do
      sam, alex = world.staff_sam, world.staff_alex

      freeze_time do
        expect(lead.assign(sam, by: actor)).to be(true)
        expect(lead.reload.assigned_to).to eq(sam)
        expect(lead.lead_activities.sole).to have_attributes(kind: "assignment", actor: actor, occurred_at: Time.current, body: nil)
      end
      travel 1.minute
      expect(lead.assign(alex, by: actor)).to be(true)
      travel 1.minute
      expect(lead.assign(nil, by: actor)).to be(true)

      expect(lead.reload.assigned_to).to be_nil
      expect(entries).to eq([
        [ "assignment", actor, { "from_id" => alex.id, "from_name" => "Alex Staff", "to_id" => nil, "to_name" => nil } ],
        [ "assignment", actor, { "from_id" => sam.id, "from_name" => "Sam Staff", "to_id" => alex.id, "to_name" => "Alex Staff" } ],
        [ "assignment", actor, { "from_id" => nil, "from_name" => nil, "to_id" => sam.id, "to_name" => "Sam Staff" } ]
      ])
    end

    it "changes and records nothing for the same assignee, or for unassigning an unassigned lead" do
      expect { expect(lead.assign(nil, by: actor)).to be(true) }.not_to change(LeadActivity, :count)

      lead.assign(world.staff_sam, by: actor)
      expect { expect(lead.assign(world.staff_sam, by: actor)).to be(true) }.not_to change(LeadActivity, :count)
    end

    it "refuses an archived lead until it is restored" do
      lead.archive!(by: actor)

      expect { expect(lead.assign(world.staff_sam, by: actor)).to be(false) }.not_to change(LeadActivity, :count)
      expect(lead.errors[:base]).to eq([ "Restore this lead before assigning it." ])
      expect(lead.reload.assigned_to).to be_nil
    end

    it "refuses someone who isn't an active staff member" do
      [ create(:user, :client), create(:user, :staff, :deactivated), create(:user) ].each do |user|
        expect { expect(lead.assign(user, by: actor)).to be(false) }.not_to change(LeadActivity, :count)
        expect(lead.errors[:assigned_to]).to eq([ "must be an active staff member" ])
        expect(lead.reload.assigned_to).to be_nil
      end
    end

    it "stays valid when its assignee is deactivated later" do
      lead.assign(world.staff_sam, by: actor)
      world.staff_sam.staff_membership.update!(deactivated_at: Time.current)

      expect(lead.reload.update(contact_name: "Priya P. Patel")).to be(true)
      expect(lead.assigned_to).to eq(world.staff_sam)
    end
  end

  describe "follow-up assignees" do
    let(:lead) { create(:lead) }

    it "are the active lead managers, by name, while the lead is unassigned" do
      create(:user, :admin, :deactivated)
      inactive_manager = world.staff_leads.tap { it.staff_membership.update!(deactivated_at: Time.current) }

      expect(lead.follow_up_assignees).to eq([ world.admin ])
      expect(lead.follow_up_assignees).not_to include(inactive_manager)
    end

    it "add the lead's assignee, but no other staff member" do
      lead.assign(world.staff_sam, by: world.admin)

      expect(lead.follow_up_assignees).to eq([ world.admin, world.staff_leads, world.staff_sam ])
      expect(lead.follow_up_assignees).not_to include(world.staff_alex)
    end

    it "drop the lead's assignee once they are deactivated" do
      lead.assign(world.staff_sam, by: world.admin)
      world.staff_sam.deactivate!(by: world.admin)

      expect(lead.follow_up_assignees).to eq([ world.admin, world.staff_leads ])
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

  describe "conversion" do
    let(:actor) { world.staff_leads }

    it "is open only to a current Won lead that isn't converted yet" do
      expect(build(:lead, :won)).to be_convertible
      expect(build(:lead, :converted)).not_to be_convertible
      expect(build(:lead, :won, archived_at: Time.current)).not_to be_convertible
      (Lead::STAGES - [ "won" ]).each do |stage|
        expect(build(:lead, stage:, lost_reason: ("No budget" if stage == "lost"))).not_to be_convertible
      end
    end

    it "keeps a converted lead at Won, changing and recording nothing" do
      lead = create(:lead, :converted)

      [ [ "negotiation" ], [ "lost", "No budget" ] ].each do |to, reason|
        attempt = Lead.find(lead.id)
        expect(attempt.change_stage(to, by: actor, lost_reason: reason)).to be(false)
        expect(attempt.errors.full_messages).to eq([ "A converted lead stays Won." ])
      end
      expect(lead.reload).to have_attributes(stage: "won", lost_reason: nil)
      expect(lead.lead_activities).to be_empty
    end

    it "lets a converted lead stay at Won, and be archived and restored" do
      lead = create(:lead, :converted)

      expect(lead.change_stage("won", by: actor)).to be(true)
      lead.archive!(by: actor)
      lead.restore!(by: actor)
      expect(lead.reload).to have_attributes(stage: "won", archived_at: nil, converted_at: be_present)
    end

    it "lists the leads converted into an organisation" do
      lead = create(:lead, :converted)

      expect(lead.client_organization.leads).to contain_exactly(lead)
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

    describe "a converted lead" do
      let(:lead) { create(:lead, :converted) }

      { client_organization_id: nil, converted_by_id: nil, stage: "negotiation" }.each do |column, value|
        it "refuses one with a #{column} of #{value.inspect}" do
          expect { lead.update_columns(column => value) }.to raise_error(ActiveRecord::StatementInvalid, /leads_converted_check/)
        end
      end

      it "allows one at Won with its organisation and converter" do
        expect(lead.reload).to have_attributes(stage: "won", client_organization_id: be_present, converted_by_id: be_present)
      end
    end
  end
end
