require "rails_helper"
require "turbo/broadcastable/test_helper"

RSpec.describe Notifications::Notifier do
  include ActiveJob::TestHelper
  include Turbo::Broadcastable::TestHelper

  def bells(user, &) = capture_turbo_stream_broadcasts([ user, :notifications ], &)

  let(:lead) { create(:lead, contact_name: "Priya Patel") }

  describe ".enquiry_received" do
    it "enqueues the event for the lead" do
      expect { described_class.enquiry_received(lead) }
        .to have_enqueued_job(NotificationJob).with("enquiry.received", lead).exactly(:once)
    end

    it "notifies each lead manager once, as the job runs, and no one else" do
      described_class.enquiry_received(lead)
      # Who manages leads is read when the job runs, not when it was enqueued.
      late_manager = create(:user, :staff, name: "Lou Late").tap { it.staff_membership.update!(can_manage_leads: true) }
      create(:user, :staff, :deactivated).staff_membership.update!(can_manage_leads: true)
      create(:user, :staff).staff_membership.update!(can_manage_leads: true, deactivated_at: Time.current)
      [ world.admin, world.staff_leads, world.staff_sam, world.staff_alex, world.staff_finance, world.acme_owner ]

      freeze_time do
        expect { perform_enqueued_jobs }.to change(Notification, :count).by(3)

        expect(Notification.all.map(&:recipient)).to contain_exactly(world.admin, world.staff_leads, late_manager)
        expect(Notification.all).to all(have_attributes(
          event: "enquiry.received", actor: nil, notifiable: lead, read_at: nil, created_at: Time.current,
          params: { "contact_name" => "Priya Patel", "service_label" => lead.service_label }))
      end
    end

    it "keeps a missing service out of the text, as nil" do
      lead.update_columns(service_label: nil)
      world.admin

      perform_enqueued_jobs { described_class.enquiry_received(lead) }

      expect(Notification.sole.params).to eq("contact_name" => "Priya Patel", "service_label" => nil)
    end
  end

  describe ".lead_assigned" do
    before { lead.assign(world.staff_sam, by: world.admin) }

    it "enqueues the event for the new assignee" do
      expect { described_class.lead_assigned(lead, to: world.staff_sam, by: world.admin) }
        .to have_enqueued_job(NotificationJob).with("lead.assigned", lead, actor: world.admin, recipient: world.staff_sam).exactly(:once)
    end

    it "notifies the assignee once, naming who assigned them" do
      perform_enqueued_jobs { described_class.lead_assigned(lead, to: world.staff_sam, by: world.admin) }

      expect(Notification.sole).to have_attributes(
        recipient: world.staff_sam, actor: world.admin, event: "lead.assigned", notifiable: lead, read_at: nil,
        params: { "contact_name" => "Priya Patel", "actor_name" => "Avery Admin" })
    end

    it "enqueues nothing for unassigning or for assigning yourself" do
      expect { described_class.lead_assigned(lead, to: nil, by: world.admin) }.not_to have_enqueued_job
      expect { described_class.lead_assigned(lead, to: world.admin, by: world.admin) }.not_to have_enqueued_job
    end

    it "writes nothing when the lead was reassigned or unassigned before the job ran" do
      described_class.lead_assigned(lead, to: world.staff_sam, by: world.admin)
      lead.assign(world.staff_alex, by: world.admin)
      described_class.lead_assigned(lead, to: world.staff_sam, by: world.admin)
      lead.assign(nil, by: world.admin)

      expect { perform_enqueued_jobs }.not_to change(Notification, :count)
    end

    it "writes nothing when the assignee lost access before the job ran" do
      described_class.lead_assigned(lead, to: world.staff_sam, by: world.admin)
      world.staff_sam.update!(deactivated_at: Time.current)
      expect { perform_enqueued_jobs }.not_to change(Notification, :count)

      alex_lead = create(:lead).tap { it.assign(world.staff_alex, by: world.admin) }
      described_class.lead_assigned(alex_lead, to: world.staff_alex, by: world.admin)
      world.staff_alex.staff_membership.update!(deactivated_at: Time.current)
      expect { perform_enqueued_jobs }.not_to change(Notification, :count)
    end

    it "writes nothing for the person who made the assignment, should the job be asked to" do
      lead.assign(world.staff_leads, by: world.staff_leads)

      expect { NotificationJob.perform_now("lead.assigned", lead, actor: world.staff_leads, recipient: world.staff_leads) }
        .not_to change(Notification, :count)
    end
  end

  describe "the bell" do
    it "replaces each recipient's bell with their new unread count once the rows exist" do
      create(:notification, recipient: world.admin)
      world.staff_leads
      described_class.enquiry_received(lead)

      admin_bells = nil
      staff_bells = bells(world.staff_leads) { admin_bells = bells(world.admin) { perform_enqueued_jobs } }

      expect(admin_bells.map { [ it["action"], it["target"] ] }).to eq([ %w[ replace notification_bell ] ])
      expect(admin_bells.first.at("template a#notification_bell")["aria-label"]).to eq("Notifications, 2 unread")
      expect(admin_bells.first.at("template a#notification_bell")["href"]).to eq("/admin/notifications")
      expect(staff_bells.first.at("template .badge").text).to eq("1")
      expect(bells(world.staff_sam)).to be_empty
    end

    it "broadcasts nothing when no one is notified" do
      lead.assign(world.staff_sam, by: world.admin)
      described_class.lead_assigned(lead, to: world.staff_sam, by: world.admin)
      lead.assign(world.staff_alex, by: world.admin)

      expect(bells(world.staff_sam) { perform_enqueued_jobs }).to be_empty
    end
  end

  describe "a queue that refuses the job" do
    before { allow(Rails.error).to receive(:report) }

    it "reports the error and carries on when the queue database is down" do
      allow_any_instance_of(NotificationJob).to receive(:enqueue)
        .and_raise(SolidQueue::Job::EnqueueError, "ActiveRecord::ConnectionNotEstablished: the queue database is down")

      expect(described_class.enquiry_received(lead)).to be_nil

      expect(Rails.error).to have_received(:report).with(instance_of(SolidQueue::Job::EnqueueError))
    end

    it "reports a job the queue declined without raising" do
      allow_any_instance_of(NotificationJob).to receive(:enqueue).and_return(false)

      expect(described_class.lead_assigned(lead, to: world.staff_sam, by: world.admin)).to be_nil

      expect(Rails.error).to have_received(:report)
        .with(an_instance_of(ActiveJob::EnqueueError).and(having_attributes(message: "The notification job was not enqueued")))
    end
  end

  describe NotificationJob do
    it "is dropped, writing nothing, when the lead no longer exists" do
      world.admin
      Notifications::Notifier.enquiry_received(lead)
      Lead.where(id: lead.id).delete_all

      expect { perform_enqueued_jobs }.not_to raise_error
      expect(Notification.count).to eq(0)
    end

    it "retries nothing, so a failed run can never notify twice" do
      expect(NotificationJob.rescue_handlers.map(&:first)).to eq([ "ActiveJob::DeserializationError" ])
    end

    it "refuses an event it doesn't know" do
      expect { NotificationJob.perform_now("lead.unknown", lead) }.to raise_error(ArgumentError, /unknown notification event/)
    end
  end
end
