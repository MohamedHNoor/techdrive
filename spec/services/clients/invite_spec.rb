require "rails_helper"

RSpec::Matchers.define_negated_matcher :not_change, :change
RSpec::Matchers.define_negated_matcher :not_have_enqueued_mail, :have_enqueued_mail

RSpec.describe Clients::Invite do
  include ActiveJob::TestHelper

  let!(:admin) { world.admin }
  let!(:organization) { world.acme }
  let(:attributes) { { name: "Casey Client", email_address: "Casey@Example.test", role: "collaborator", billing_contact: "1", approver: "0" } }

  def invite(**overrides) = described_class.new(**attributes, **overrides)
  def save(invitation = invite) = invitation.save(organization: organization, invited_by: admin)
  def nothing_written = not_change(User, :count).and(not_change(OrganizationMembership, :count))
    .and(not_change(AuditLog, :count)).and(not_have_enqueued_mail)

  context "with a new address" do
    it "creates a pending account and a membership with the given role and flags" do
      freeze_time
      invitation = invite

      expect(save(invitation)).to be(true)

      user = User.find_by!(email_address: "casey@example.test")
      expect(user).to have_attributes(name: "Casey Client", invitation_sent_at: Time.current, invitation_accepted_at: nil)
      expect(invitation.membership).to be_persisted.and(have_attributes(user: user, client_organization: organization,
        role: "collaborator", billing_contact: true, approver: false, invited_by: admin, deactivated_at: nil))
      expect(invitation).to be_invitation_link_sent
    end

    it "gives the account a random password nobody knows" do
      save

      expect(User.authenticate_by(email_address: "casey@example.test", password: "")).to be_nil
      expect(User.authenticate_by(email_address: "casey@example.test", password: "correct-horse-battery")).to be_nil
    end

    it "audits the new membership and the invitation" do
      invitation = invite
      save(invitation)

      expect(AuditLog.where(action: "organization_membership.changed").sole).to have_attributes(actor: admin,
        auditable: invitation.membership, client_organization: organization, visibility: "internal",
        metadata: { "change" => "added", "role" => "collaborator", "billing_contact" => true, "approver" => false })
      expect(AuditLog.where(action: "user.invited").sole).to have_attributes(actor: admin,
        auditable: invitation.membership.user, client_organization: organization, visibility: "internal",
        metadata: { "organization_membership_id" => invitation.membership.id, "role" => "collaborator" })
    end

    it "enqueues exactly one client invitation email, after the records are committed" do
      outside = User.connection.open_transactions
      inside_at_enqueue = nil
      allow(InvitationMailer).to receive(:client_invitation).and_wrap_original do |original, *args, **kwargs|
        inside_at_enqueue = User.connection.open_transactions
        original.call(*args, **kwargs)
      end

      expect { save }.to have_enqueued_mail(InvitationMailer, :client_invitation).exactly(:once)
      expect(inside_at_enqueue).to eq(outside)
    end

    it "stores both flags for an owner" do
      invitation = invite(role: "owner", billing_contact: "0", approver: "0")

      save(invitation)

      expect(invitation.membership.reload).to have_attributes(role: "owner", billing_contact: true, approver: true)
    end

    it "puts each error on its own field and writes nothing" do
      invitation = invite(name: "", email_address: "nope", role: "admin", billing_contact: "")

      expect { expect(save(invitation)).to be(false) }.to nothing_written
      expect(invitation.errors.attribute_names).to contain_exactly(:name, :email_address, :role, :billing_contact)
    end
  end

  context "with a client account that has accepted its invitation" do
    let!(:existing) { world.globex_collaborator }

    it "adds the membership, keeps the account's name and sends the access notice" do
      invitation = invite(email_address: existing.email_address, name: "Someone Else")

      expect { expect(save(invitation)).to be(true) }.not_to change(User, :count)

      expect(invitation.membership.user).to eq(existing)
      expect(existing.reload).to have_attributes(name: "Globex Collaborator", invitation_accepted_at: be_present)
      expect(existing.client_organizations).to contain_exactly(world.globex, organization)
      expect(invitation).not_to be_invitation_link_sent
      expect(AuditLog.where(action: "user.invited")).to be_none
      expect(AuditLog.where(action: "organization_membership.changed").sole.auditable).to eq(invitation.membership)
      expect(enqueued_jobs.size).to eq(1)
    end

    it "does not move the account's invitation time" do
      expect { save(invite(email_address: existing.email_address)) }.not_to(change { existing.reload.invitation_sent_at })
    end
  end

  context "with an account whose invitation is still pending" do
    let(:pending) do
      create(:user, :invited, name: "Pat Pending", email_address: "pat@example.test", invitation_sent_at: 2.days.ago).tap do
        create(:organization_membership, user: it, client_organization: world.globex)
      end
    end

    it "sends a fresh link that replaces the earlier one" do
      old_token = pending.generate_token_for(:invitation)
      invitation = invite(email_address: "pat@example.test")

      freeze_time
      expect(save(invitation)).to be(true)

      expect(pending.reload.invitation_sent_at).to eq(Time.current)
      expect(User.find_by_token_for(:invitation, old_token)).to be_nil
      expect(User.find_by_token_for(:invitation, pending.generate_token_for(:invitation))).to eq(pending)
      expect(invitation).to be_invitation_link_sent
      expect(AuditLog.where(action: "user.invited").sole.auditable).to eq(pending)
    end
  end

  context "when the address is refused" do
    it "refuses a staff member's address (ADR-024)" do
      invitation = invite(email_address: world.staff_sam.email_address)

      expect { expect(save(invitation)).to be(false) }.to nothing_written
      expect(invitation.errors[:email_address]).to contain_exactly(described_class::STAFF_MESSAGE)
    end

    it "refuses a deactivated account" do
      deactivated = create(:user, :deactivated, email_address: "gone@example.test")
      invitation = invite(email_address: deactivated.email_address)

      expect { expect(save(invitation)).to be(false) }.to nothing_written
      expect(invitation.errors[:email_address]).to contain_exactly("belongs to a deactivated account")
    end

    it "refuses an existing contact of the organisation, active or deactivated" do
      contact = world.acme_collaborator
      invitation = invite(email_address: contact.email_address.upcase)

      expect { expect(save(invitation)).to be(false) }.to nothing_written
      expect(invitation.errors[:email_address]).to contain_exactly("belongs to an existing contact of this client")

      contact.organization_memberships.sole.update!(deactivated_at: Time.current)
      invitation = invite(email_address: contact.email_address)

      expect { expect(save(invitation)).to be(false) }.to nothing_written
      expect(invitation.errors[:email_address])
        .to contain_exactly("belongs to a deactivated contact of this client. Reactivate them instead")
    end

    it "does not move a pending account's invitation time" do
      pending = create(:user, :invited, :staff, invitation_sent_at: 2.days.ago)

      expect { save(invite(email_address: pending.email_address)) }.not_to(change { pending.reload.invitation_sent_at })
    end
  end

  it "reports a duplicate inserted by a concurrent request on the email field" do
    invitation = invite
    allow_any_instance_of(OrganizationMembership).to receive(:save!).and_raise(ActiveRecord::RecordNotUnique)

    expect { expect(save(invitation)).to be(false) }.to nothing_written
    expect(invitation.errors[:email_address]).to include("has already been taken")
  end

  it "writes nothing when the audit record cannot be written" do
    allow(AuditLog).to receive(:record!).and_raise(ActiveRecord::RecordInvalid)

    expect { save rescue nil }.to nothing_written
  end

  describe "saving without sending, for a caller's own transaction (feature 23)" do
    it "saves the contact and its audit entries but enqueues no email until #deliver" do
      invitation = invite

      expect { expect(invitation.save_without_sending(organization:, invited_by: admin)).to be(true) }
        .to change(OrganizationMembership, :count).by(1).and change(AuditLog, :count).by(2).and not_have_enqueued_mail
      expect(invitation.membership).to be_persisted

      expect { invitation.deliver }.to have_enqueued_mail(InvitationMailer, :client_invitation).exactly(:once)
        .with(invitation.membership, invited_by: admin)
    end

    it "returns false with the errors on their fields, writing nothing" do
      invitation = invite(name: "", email_address: "not-an-address")

      expect { expect(invitation.save_without_sending(organization:, invited_by: admin)).to be(false) }.to nothing_written
      expect(invitation.errors.attribute_names).to contain_exactly(:name, :email_address)
    end

    it "leaves a duplicate insert to the caller" do
      allow_any_instance_of(OrganizationMembership).to receive(:save!).and_raise(ActiveRecord::RecordNotUnique)

      expect { invite.save_without_sending(organization:, invited_by: admin) }.to raise_error(ActiveRecord::RecordNotUnique)
    end
  end

  describe "two invites of the same person at once", concurrency: %w[ email_deliveries ] do
    # Thread A locks the person's user row and pauses before inserting the
    # membership; thread B must wait on that lock, then see A's membership and
    # answer with the form error. Without the lock before the checks, B passed
    # them before waiting and raised ActiveRecord::RecordInvalid on save (F-57).
    #
    # These rows are really committed, so they are deleted by id, children
    # first, pass or fail. The outer `let!` records are turned off here.
    let(:admin) { nil }
    let(:organization) { nil }

    after do
      next unless @organization

      people = [ @actor, @contact ].compact.map(&:id)
      memberships = OrganizationMembership.where(client_organization_id: @organization.id)
      AuditLog.where(client_organization_id: @organization.id).or(AuditLog.where(actor_id: people))
        .or(AuditLog.where(auditable_id: [ *memberships.ids, *people ])).delete_all
      memberships.delete_all
      StaffMembership.where(user_id: people).delete_all
      User.where(id: people).delete_all
      ClientOrganization.where(id: @organization.id).delete_all
    end

    def waiting_on_a_lock?
      ActiveRecord::Base.connection.select_value(
        "SELECT count(*) FROM pg_stat_activity WHERE datname = current_database() AND wait_event_type = 'Lock'").to_i.positive?
    end

    it "adds the person once and tells the second request they are already a contact" do
      actor = @actor = create(:user, :admin)
      organization = @organization = create(:client_organization, name: "Harbour Clinics")
      contact = @contact = create(:user, name: "Aroha Ngata", email_address: "aroha@harbour.test")
      a_paused = Queue.new
      a_release = Queue.new
      results = {}
      invitations = {}

      allow_any_instance_of(OrganizationMembership).to receive(:save!).and_wrap_original do |original, *args, **options|
        if Thread.current[:pause_before_membership]
          a_paused << true
          a_release.pop
        end
        original.call(*args, **options)
      end

      run = lambda do |name, pause|
        Thread.new do
          Thread.current[:pause_before_membership] = pause
          ActiveRecord::Base.connection_pool.with_connection do
            invitations[name] = described_class.new(name: "Aroha Ngata", email_address: contact.email_address, role: "collaborator")
            results[name] = invitations[name].save(organization: ClientOrganization.find(organization.id), invited_by: actor)
          rescue => error
            results[name] = error
          end
        end.tap { it.report_on_exception = false }
      end

      thread_a = run.(:first, true)
      a_paused.pop(timeout: 10) or (thread_a.join(1); raise "thread A did not reach its membership insert within 10 seconds")
      thread_b = run.(:second, false)
      50.times { break if waiting_on_a_lock?; sleep 0.1 }
      b_waited = waiting_on_a_lock?
      a_release << true
      [ thread_a, thread_b ].each { it.join(15) or raise "a thread did not finish" }

      expect(b_waited).to be(true)
      expect(results).to eq(first: true, second: false)
      expect(invitations[:second].errors.full_messages).to eq([ "Email address belongs to an existing contact of this client" ])
      expect(OrganizationMembership.where(client_organization: organization, user: contact).count).to eq(1)
    end
  end
end
