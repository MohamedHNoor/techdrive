require "rails_helper"

RSpec::Matchers.define_negated_matcher :not_change, :change
RSpec::Matchers.define_negated_matcher :not_have_enqueued_mail, :have_enqueued_mail

RSpec.describe Crm::LeadConversion do
  let!(:actor) { world.staff_leads }
  let!(:lead) do
    create(:lead, :won, contact_name: "Aroha Ngata", email: "Aroha@Harbour.test", company_name: "Harbour Clinics", country: "NZ")
  end

  # The form as staff submit it: filled from the lead, then changed.
  def conversion(record = lead, **changes)
    described_class.for(Lead.find(record.id)).tap { it.assign_attributes(changes) }
  end

  def nothing_written
    not_change(ClientOrganization, :count).and(not_change(OrganizationMembership, :count)).and(not_change(User, :count))
      .and(not_change(AuditLog, :count)).and(not_change(LeadActivity, :count)).and(not_have_enqueued_mail)
  end

  def not_converted(record = lead) = have_attributes(converted_at: nil, converted_by_id: nil, client_organization_id: nil)

  it "fills the form from the lead, with a new organisation and an owner" do
    expect(described_class.for(lead)).to have_attributes(
      organization_choice: "new", organization_name: "Harbour Clinics", country: "NZ", client_organization_id: nil,
      contact_name: "Aroha Ngata", contact_email: "aroha@harbour.test", role: "owner")
    expect(described_class.for(create(:lead, :won, company_name: nil, contact_name: "Sam Rivers")).organization_name).to eq("Sam Rivers")
  end

  describe "into a new organisation" do
    it "creates it from the lead, invites the contact as its owner and records the conversion" do
      form = conversion

      freeze_time do
        expect { expect(form.call(by: actor)).to eq(:converted) }
          .to change(ClientOrganization, :count).by(1).and have_enqueued_mail(InvitationMailer, :client_invitation).exactly(:once)

        organization = form.organization
        expect(organization).to have_attributes(name: "Harbour Clinics", country: "NZ", default_currency: "NZD", status: "active")
        expect(form).to be_organization_created.and be_invited
        expect(lead.reload).to have_attributes(stage: "won", converted_at: Time.current, converted_by: actor, client_organization: organization)

        membership = organization.organization_memberships.sole
        expect(membership).to have_attributes(role: "owner", invited_by: actor)
        expect(membership.user).to have_attributes(name: "Aroha Ngata", email_address: "aroha@harbour.test", invitation_accepted_at: nil)
        expect(form.membership).to eq(membership)

        expect(lead.lead_activities.sole).to have_attributes(
          kind: "conversion", actor:, occurred_at: Time.current, body: nil,
          metadata: { "client_organization_id" => organization.id, "client_organization_name" => "Harbour Clinics",
                      "organization_created" => true, "contact_invited" => true })
        expect(AuditLog.find_by!(action: "lead.converted")).to have_attributes(
          actor:, auditable: lead, client_organization: organization,
          metadata: { "client_organization_id" => organization.id, "organization_created" => true,
                      "organization_membership_id" => membership.id, "contact_invited" => true })
      end
    end

    it "gives a client outside New Zealand USD" do
      form = conversion(create(:lead, :won, country: "AU"))

      expect(form.call(by: actor)).to eq(:converted)
      expect(form.organization).to have_attributes(country: "AU", default_currency: "USD")
    end

    it "enqueues the email only once the conversion has committed" do
      outside = Lead.connection.open_transactions
      inside_at_enqueue = nil
      allow(InvitationMailer).to receive(:client_invitation).and_wrap_original do |original, *args, **kwargs|
        inside_at_enqueue = Lead.connection.open_transactions
        original.call(*args, **kwargs)
      end

      expect(conversion.call(by: actor)).to eq(:converted)
      expect(inside_at_enqueue).to eq(outside)
    end

    it "puts the organisation's errors on its fields, writing nothing" do
      form = conversion(organization_name: " ", country: "ZZ")

      expect { expect(form.call(by: actor)).to eq(:invalid) }.to nothing_written
      expect(form.errors.full_messages).to contain_exactly("Organisation name can't be blank", "Country must be chosen from the list")
      expect(lead.reload).to not_converted
    end
  end

  describe "into an existing organisation" do
    let(:organization) { create(:client_organization, name: "Harbour Group", country: "AU") }

    it "links it and invites the contact, creating no organisation" do
      form = conversion(organization_choice: "existing", client_organization_id: organization.id, role: "collaborator")

      expect { expect(form.call(by: actor)).to eq(:converted) }
        .to not_change(ClientOrganization, :count).and have_enqueued_mail(InvitationMailer, :client_invitation)

      expect(form).not_to be_organization_created
      expect(lead.reload.client_organization).to eq(organization)
      expect(organization.organization_memberships.sole).to have_attributes(role: "collaborator")
      expect(lead.lead_activities.sole.metadata).to include("organization_created" => false, "contact_invited" => true)
    end

    it "links an active contact of that organisation as they are, sending nothing" do
      contact = create(:user, name: "Aroha N.", email_address: "aroha@harbour.test")
      existing = create(:organization_membership, user: contact, client_organization: organization, role: "collaborator")
      form = conversion(organization_choice: "existing", client_organization_id: organization.id)

      expect { expect(form.call(by: actor)).to eq(:converted) }
        .to not_change(OrganizationMembership, :count).and not_change(User, :count).and not_have_enqueued_mail

      expect(form).not_to be_invited
      expect(form.membership).to eq(existing)
      expect(existing.reload).to have_attributes(role: "collaborator")
      expect(AuditLog.find_by!(action: "lead.converted").metadata)
        .to include("organization_membership_id" => existing.id, "contact_invited" => false)
    end

    it "is an inactive one too" do
      organization.update!(status: "inactive")

      expect(conversion(organization_choice: "existing", client_organization_id: organization.id).call(by: actor)).to eq(:converted)
    end

    it "refuses a pick from the list while New organisation is chosen, writing and sending nothing" do
      form = conversion(organization_choice: "new", client_organization_id: organization.id)

      expect { expect(form.call(by: actor)).to eq(:invalid) }.to nothing_written
      expect(form.errors.full_messages).to eq(
        [ "Organisation must be left blank to create a new organisation. To link this one, choose Existing organisation" ])
      expect(lead.reload).to not_converted
    end

    it "refuses a missing, unknown or archived choice, saying which, and writes nothing" do
      [
        [ nil, "Organisation must be chosen" ],
        [ "", "Organisation must be chosen" ],
        [ SecureRandom.uuid, "Organisation must be chosen from the list" ],
        [ "not-an-id", "Organisation must be chosen from the list" ],
        [ create(:client_organization, :archived).id, "Organisation has been archived" ]
      ].each do |choice, message|
        form = conversion(organization_choice: "existing", client_organization_id: choice)

        expect { expect(form.call(by: actor)).to eq(:invalid) }.to nothing_written
        expect(form.errors.full_messages).to eq([ message ]), choice.inspect
      end
      expect(lead.reload).to not_converted
    end

    it "refuses one archived after the form was filled in, writing nothing" do
      allow_any_instance_of(ClientOrganization).to receive(:lock!).and_wrap_original do |original, *args|
        ClientOrganization.where(id: original.receiver.id).update_all(status: "archived", archived_at: Time.current)
        original.call(*args)
      end
      form = conversion(organization_choice: "existing", client_organization_id: organization.id)

      expect { expect(form.call(by: actor)).to eq(:invalid) }.to nothing_written
      expect(form.errors.full_messages).to eq([ "Organisation has been archived" ])
    end
  end

  describe "a contact that can't be added" do
    it "puts the reason on the contact's fields and rolls back the new organisation" do
      [
        [ { contact_email: world.staff_alex.email_address }, [ "Contact email #{Clients::Invite::STAFF_MESSAGE}" ] ],
        [ { contact_name: "", contact_email: "nope" }, [ "Contact name can't be blank", "Contact email is invalid" ] ],
        [ { role: "boss" }, [ "Role is not included in the list" ] ]
      ].each do |changes, messages|
        form = conversion(**changes)

        expect { expect(form.call(by: actor)).to eq(:invalid) }.to nothing_written
        expect(form.errors.full_messages).to match_array(messages)
        expect(form.organization).to be_new_record
      end
      expect(lead.reload).to not_converted
    end

    it "refuses a deactivated contact of the chosen organisation" do
      organization = world.acme
      contact = create(:user, email_address: "aroha@harbour.test")
      create(:organization_membership, user: contact, client_organization: organization, deactivated_at: 1.day.ago)
      form = conversion(organization_choice: "existing", client_organization_id: organization.id)

      expect { expect(form.call(by: actor)).to eq(:invalid) }.to nothing_written
      expect(form.errors[:contact_email]).to contain_exactly(a_string_including("deactivated contact"))
    end

    it "reports a contact added by another request meanwhile on the email field, writing nothing" do
      allow_any_instance_of(OrganizationMembership).to receive(:save!).and_raise(ActiveRecord::RecordNotUnique)
      form = conversion

      expect { expect(form.call(by: actor)).to eq(:invalid) }.to nothing_written
      expect(form.errors[:contact_email]).to include("has already been taken")
    end
  end

  describe "a lead that can't be converted" do
    it "refuses an archived lead or one that isn't Won, writing nothing" do
      [ create(:lead, :won, archived_at: Time.current), create(:lead, stage: "negotiation") ].each do |record|
        expect { expect(conversion(record).call(by: actor)).to eq(:not_convertible) }.to nothing_written
        expect(record.reload).to not_converted
      end
    end

    it "answers already converted for a converted lead, writing nothing" do
      converted = create(:lead, :converted)

      expect { expect(conversion(converted).call(by: actor)).to eq(:already_converted) }.to nothing_written
    end

    it "reads the lead again under its lock" do
      form = conversion
      Lead.where(id: lead.id).update_all(stage: "negotiation")

      expect(form.call(by: actor)).to eq(:not_convertible)
    end
  end

  it "rolls everything back when a later write fails, sending nothing" do
    allow(AuditLog).to receive(:record!).and_wrap_original do |original, **attributes|
      raise ActiveRecord::RecordInvalid if attributes[:action] == "lead.converted"

      original.call(**attributes)
    end

    expect { conversion.call(by: actor) rescue nil }.to nothing_written
    expect(lead.reload).to not_converted
  end

  describe "a conversion and a Contacts tab invite of the same person at once",
           concurrency: %w[ email_deliveries ] do
    # Thread A is the Contacts tab: its validation locks the person's user row,
    # then it pauses before inserting the membership. Thread B converts into the
    # same organisation, locks it and waits on that user row. When A goes on,
    # its insert takes a foreign-key share lock on the organisation. With an
    # update lock there, A and B would wait on each other until PostgreSQL
    # aborted one as a deadlock (F-57); with a share lock A saves, then B finds
    # the person already a contact.
    #
    # These rows are really committed, so they are deleted by id, children
    # first, pass or fail. The outer `let!` records are turned off here.
    let(:actor) { nil }
    let(:lead) { nil }

    after do
      next unless @organization

      people = [ @actor, @contact ].compact.map(&:id)
      memberships = OrganizationMembership.where(client_organization_id: @organization.id)
      AuditLog.where(client_organization_id: @organization.id).or(AuditLog.where(actor_id: people))
        .or(AuditLog.where(auditable_id: [ *memberships.ids, *people, @lead&.id ].compact)).delete_all
      LeadActivity.where(lead_id: @lead.id).delete_all if @lead
      Lead.where(id: @lead.id).delete_all if @lead
      memberships.delete_all
      StaffMembership.where(user_id: people).delete_all
      User.where(id: people).delete_all
      ClientOrganization.where(id: @organization.id).delete_all
    end

    def waiting_on_a_lock?
      ActiveRecord::Base.connection.select_value(
        "SELECT count(*) FROM pg_stat_activity WHERE datname = current_database() AND wait_event_type = 'Lock'").to_i.positive?
    end

    it "saves the invite and refuses the conversion, without a deadlock" do
      actor = @actor = create(:user, :admin)
      organization = @organization = create(:client_organization, name: "Harbour Clinics")
      contact = @contact = create(:user, name: "Aroha Ngata", email_address: "aroha@harbour.test")
      lead = @lead = create(:lead, :won, contact_name: "Aroha Ngata", email: contact.email_address)
      a_paused = Queue.new
      a_release = Queue.new
      results = {}

      allow_any_instance_of(OrganizationMembership).to receive(:save!).and_wrap_original do |original, *args, **options|
        if Thread.current[:pause_before_membership]
          a_paused << true
          a_release.pop
        end
        original.call(*args, **options)
      end

      thread_a = Thread.new do
        Thread.current[:pause_before_membership] = true
        ActiveRecord::Base.connection_pool.with_connection do
          results[:invite] = Clients::Invite.new(name: "Aroha Ngata", email_address: contact.email_address, role: "collaborator")
                                            .save(organization: ClientOrganization.find(organization.id), invited_by: actor)
        rescue => error
          results[:invite] = error
        end
      end.tap { it.report_on_exception = false }
      a_paused.pop(timeout: 10) or (thread_a.join(1); raise "thread A did not reach its membership insert within 10 seconds")

      conversion = nil
      thread_b = Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          conversion = described_class.for(Lead.find(lead.id))
          conversion.assign_attributes(organization_choice: "existing", client_organization_id: organization.id)
          results[:conversion] = conversion.call(by: actor)
        rescue => error
          results[:conversion] = error
        end
      end.tap { it.report_on_exception = false }

      50.times { break if waiting_on_a_lock?; sleep 0.1 }
      b_waited = waiting_on_a_lock?
      a_release << true
      [ thread_a, thread_b ].each { it.join(15) or raise "a thread did not finish" }

      expect(b_waited).to be(true)
      expect(results).to eq(invite: true, conversion: :invalid)
      expect(conversion.errors.full_messages).to eq([ "Contact email belongs to an existing contact of this client" ])
      expect(OrganizationMembership.where(client_organization: organization, user: contact).count).to eq(1)
      expect(lead.reload.converted_at).to be_nil
      expect(AuditLog.where(action: "lead.converted", auditable_id: lead.id)).to be_empty
    end
  end

  describe "two conversions of the same lead at once",
           concurrency: %w[ email_deliveries ] do
    # Thread A converts and keeps its transaction open. Thread B must wait on the
    # lead's row lock, then find it converted. Without the lock both would
    # convert it, making two organisations and two contacts.
    #
    # These rows are really committed, so the ones this example made are
    # deleted by id, children first, pass or fail. The outer `let!` records are
    # turned off here: committed SpecWorld records would be left behind.
    let(:actor) { nil }
    let(:lead) { nil }

    after do
      next unless @lead

      organization_ids = ClientOrganization.where(name: "Harbour Clinics").ids
      memberships = OrganizationMembership.where(client_organization_id: organization_ids)
      contact_ids = memberships.pluck(:user_id)
      AuditLog.where(auditable_id: [ @lead.id, *memberships.ids, *contact_ids ]).delete_all
      LeadActivity.where(lead_id: @lead.id).delete_all
      Lead.where(id: @lead.id).delete_all
      memberships.delete_all
      User.where(id: contact_ids).delete_all
      ClientOrganization.where(id: organization_ids).delete_all
      StaffMembership.where(user_id: @actor.id).delete_all
      User.where(id: @actor.id).delete_all
    end

    it "converts it once" do
      actor = @actor = create(:user, :admin)
      lead = @lead = create(:lead, :won, company_name: "Harbour Clinics", email: "aroha@harbour.test")
      a_converted = Queue.new
      a_release = Queue.new
      results = Queue.new

      thread_a = Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          Lead.transaction do
            results << described_class.for(Lead.find(lead.id)).call(by: actor)
            a_converted << true
            a_release.pop
          end
        end
      end.tap { it.report_on_exception = false }
      a_converted.pop(timeout: 10) or (thread_a.join(1); raise "thread A did not convert within 10 seconds")

      b_done = Queue.new
      thread_b = Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          results << described_class.for(Lead.find(lead.id)).call(by: actor)
          b_done << true
        end
      end.tap { it.report_on_exception = false }

      sleep 0.3 # long enough for B's lock request to reach the database
      b_finished_first = !b_done.empty?
      a_release << true
      [ thread_a, thread_b ].each { it.join(10) or raise "a thread did not finish" }

      expect(b_finished_first).to be(false)
      expect([ results.pop, results.pop ]).to eq(%i[ converted already_converted ])
      expect(ClientOrganization.where(name: "Harbour Clinics").count).to eq(1)
      expect(OrganizationMembership.where(client_organization: lead.reload.client_organization).count).to eq(1)
      expect(AuditLog.where(action: "lead.converted", auditable_id: lead.id).count).to eq(1)
    end
  end
end
