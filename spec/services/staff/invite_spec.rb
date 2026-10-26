require "rails_helper"

RSpec::Matchers.define_negated_matcher :not_change, :change
RSpec::Matchers.define_negated_matcher :not_have_enqueued_mail, :have_enqueued_mail

RSpec.describe Staff::Invite do
  include ActiveJob::TestHelper

  let!(:admin) { create(:user, :admin) }
  let(:attributes) do
    { name: "Riley Staff", email_address: "Riley@Example.test", job_title: "Designer",
      can_manage_content: "1", can_view_finance: "0" }
  end

  def invite(**overrides) = described_class.new(**attributes, **overrides)

  it "creates a pending user with a staff membership carrying the given flags" do
    freeze_time
    invitation = invite

    expect(invitation.save(invited_by: admin)).to be(true)

    user = invitation.user
    expect(user).to be_persisted.and(be_staff).and(have_attributes(email_address: "riley@example.test",
      invitation_sent_at: Time.current, invitation_accepted_at: nil))
    expect(user.staff_membership).to have_attributes(role: "staff", job_title: "Designer", can_manage_content: true,
      can_manage_leads: false, can_view_finance: false, can_manage_finance: false)
  end

  it "stores the chosen job role" do
    invitation = invite(role: "customer_support")

    expect(invitation.save(invited_by: admin)).to be(true)
    expect(invitation.user.staff_membership.role).to eq("customer_support")
    expect(AuditLog.where(action: "staff.created").sole.metadata["role"]).to eq("customer_support")
  end

  it "never invites an administrator" do
    invitation = invite(role: "admin")

    expect { expect(invitation.save(invited_by: admin)).to be(false) }.not_to change(User, :count)
    expect(invitation.errors[:role]).to include("is not included in the list")
  end

  it "gives the user a random password nobody knows" do
    invitation = invite
    invitation.save(invited_by: admin)

    expect(invitation.user.password_digest).to be_present
    expect(User.authenticate_by(email_address: "riley@example.test", password: "")).to be_nil
    expect(User.authenticate_by(email_address: "riley@example.test", password: "correct-horse-battery")).to be_nil
  end

  it "records who invited the user" do
    invitation = invite
    invitation.save(invited_by: admin)

    expect(AuditLog.where(action: "staff.created").sole).to have_attributes(actor: admin, auditable: invitation.user,
      metadata: { "role" => "staff", "flags" => [ "manage_content" ] })
    expect(AuditLog.where(action: "user.invited").sole).to have_attributes(actor: admin, auditable: invitation.user)
  end

  it "enqueues exactly one invitation email" do
    expect { invite.save(invited_by: admin) }.to have_enqueued_mail(InvitationMailer, :staff_invitation).exactly(:once)
  end

  it "enqueues the email only after the records are committed" do
    outside = User.connection.open_transactions
    inside_at_enqueue = nil
    allow(InvitationMailer).to receive(:staff_invitation).and_wrap_original do |original, *args, **kwargs|
      inside_at_enqueue = User.connection.open_transactions
      original.call(*args, **kwargs)
    end

    invite.save(invited_by: admin)

    expect(inside_at_enqueue).to eq(outside)
  end

  it "refuses an address that already has an account, case-insensitively, and writes nothing" do
    create(:user, email_address: "riley@example.test")
    invitation = invite

    expect { expect(invitation.save(invited_by: admin)).to be(false) }
      .to not_change(User, :count).and(not_change(AuditLog, :count)).and(not_have_enqueued_mail)
    expect(invitation.errors[:email_address]).to include("has already been taken")
  end

  it "refuses a client user's address" do
    create(:user, :client, email_address: "riley@example.test")
    invitation = invite

    expect(invitation.save(invited_by: admin)).to be(false)
    expect(invitation.errors[:email_address]).to include("has already been taken")
  end

  it "reports a duplicate inserted by a concurrent request on the email field" do
    invitation = invite
    allow_any_instance_of(User).to receive(:save!).and_raise(ActiveRecord::RecordNotUnique)

    expect(invitation.save(invited_by: admin)).to be(false)
    expect(invitation.errors[:email_address]).to include("has already been taken")
  end

  it "refuses manage finance without view finance" do
    invitation = invite(can_manage_finance: "1")

    expect { invitation.save(invited_by: admin) }.not_to change(User, :count)
    expect(invitation.errors[:can_manage_finance]).to include("requires view finance")
  end

  it "puts each error on its own field" do
    invitation = invite(name: "", email_address: "nope", can_manage_finance: "1")

    expect(invitation.save(invited_by: admin)).to be(false)
    expect(invitation.errors.attribute_names).to contain_exactly(:name, :email_address, :can_manage_finance)
  end

  it "writes nothing when the audit record cannot be written" do
    allow(AuditLog).to receive(:record!).and_raise(ActiveRecord::RecordInvalid)

    expect { invite.save(invited_by: admin) rescue nil }.to not_change(User, :count).and(not_have_enqueued_mail)
  end
end
