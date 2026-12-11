require "rails_helper"

RSpec.describe FollowUpReminderJob, type: :job do
  include ActiveJob::TestHelper

  let(:lead) { create(:lead).tap { it.assign(world.staff_sam, by: world.admin) } }

  def follow_up(**attributes) = create(:follow_up, lead: lead, assigned_to: world.staff_sam, **attributes)
  def reminders = EmailDelivery.where(mailer: "CrmMailer", action: "follow_up_reminder")

  before { freeze_time }

  it "emails the assignee of a follow-up that has come due, once" do
    due = follow_up(due_at: 1.minute.ago)

    perform_enqueued_jobs { described_class.perform_now }

    expect(due.reload.reminder_sent_at).to eq(Time.current)
    expect(reminders.sole).to have_attributes(record: due, recipient: world.staff_sam.email_address, status: "sent")
    expect(ActionMailer::Base.deliveries.sole.to).to eq([ world.staff_sam.email_address ])

    travel 1.hour
    expect { perform_enqueued_jobs { described_class.perform_now } }.not_to change { [ reminders.count, ActionMailer::Base.deliveries.size ] }
  end

  it "counts a follow-up due exactly now as due" do
    due = follow_up(due_at: Time.current)

    described_class.perform_now

    expect(reminders.sole.record).to eq(due)
  end

  it "sends nothing for a follow-up not yet due, already done or already reminded" do
    follow_up(due_at: 1.minute.from_now)
    follow_up(due_at: 1.hour.ago, completed_at: 5.minutes.ago, completed_by: world.staff_sam)
    follow_up(due_at: 1.hour.ago, reminder_sent_at: 30.minutes.ago)

    expect { described_class.perform_now }.not_to have_enqueued_mail
    expect(reminders).to be_empty
  end

  it "skips an archived lead, and sends once it is restored" do
    due = follow_up(due_at: 1.hour.ago)
    lead.archive!(by: world.admin)

    described_class.perform_now
    expect(due.reload.reminder_sent_at).to be_nil

    lead.restore!(by: world.admin)
    described_class.perform_now
    expect(reminders.sole.record).to eq(due)
  end

  it "skips an assignee who can no longer open the lead, and sends once they can again" do
    due = follow_up(due_at: 1.hour.ago)
    lead.assign(world.staff_alex, by: world.admin)

    described_class.perform_now
    expect(due.reload.reminder_sent_at).to be_nil
    expect(reminders).to be_empty

    lead.assign(world.staff_sam, by: world.admin)
    described_class.perform_now
    expect(reminders.sole).to have_attributes(record: due, recipient: world.staff_sam.email_address)
  end

  it "skips a deactivated assignee" do
    due = follow_up(due_at: 1.hour.ago)
    world.staff_sam.deactivate!(by: world.admin)

    described_class.perform_now

    expect(due.reload.reminder_sent_at).to be_nil
    expect(reminders).to be_empty
  end

  it "reminds lead managers about follow-ups on leads assigned to someone else" do
    due = follow_up(due_at: 1.hour.ago, assigned_to: world.staff_leads)

    described_class.perform_now

    expect(reminders.sole).to have_attributes(record: due, recipient: world.staff_leads.email_address)
  end

  it "still reminds about won and lost leads" do
    due = follow_up(due_at: 1.hour.ago)
    lead.change_stage("lost", by: world.admin, lost_reason: "No budget")

    described_class.perform_now

    expect(reminders.sole.record).to eq(due)
  end

  it "keeps the claim when the email can't be queued, and reports the failure" do
    due = follow_up(due_at: 1.hour.ago)
    allow_any_instance_of(ActionMailer::Parameterized::MessageDelivery).to receive(:deliver_later).and_return(false)
    allow(Rails.error).to receive(:report)

    described_class.perform_now

    expect(due.reload.reminder_sent_at).to eq(Time.current)
    expect(reminders.sole.status).to eq("failed")
    expect(Rails.error).to have_received(:report).with(an_instance_of(ActiveJob::EnqueueError))
  end

  it "runs on the low queue" do
    expect { described_class.perform_later }.to have_enqueued_job(described_class).on_queue("low")
  end
end
