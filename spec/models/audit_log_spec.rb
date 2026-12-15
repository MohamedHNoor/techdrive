require "rails_helper"

RSpec.describe AuditLog do
  describe ".record!" do
    it "records a user action against the actor" do
      user = create(:user)

      log = AuditLog.record!(action: "session.created", actor: user, auditable: user, metadata: { session_id: "abc" })

      expect(log).to have_attributes(action: "session.created", actor: user, actor_label: "user", auditable: user,
        visibility: "internal", metadata: { "session_id" => "abc" })
    end

    it "records the client organisation for timelines" do
      organization = create(:client_organization)

      expect(AuditLog.record!(action: "x.y", client_organization: organization).client_organization).to eq(organization)
    end

    it "labels an action without an actor as system" do
      log = AuditLog.record!(action: "staff.created")

      expect(log.actor).to be_nil
      expect(log.actor_label).to eq("system")
    end

    it "copies the request context from Current" do
      Current.set(ip_address: "203.0.113.7", user_agent: "Browser/1.0", request_id: "req-123") do
        log = AuditLog.record!(action: "session.failed")

        expect(log.reload.ip_address.to_s).to eq("203.0.113.7")
        expect(log).to have_attributes(user_agent: "Browser/1.0", request_id: "req-123")
      end
    end
  end

  it "labels a proposal recipient acting through a signed link, in the model and the database" do
    log = AuditLog.record!(action: "proposal.viewed", actor_label: "recipient")

    expect(log.reload.actor_label).to eq("recipient")
    expect { AuditLog.where(id: log.id).update_all(actor_label: "recipient") }.not_to raise_error
  end

  it "rejects an unknown actor label" do
    expect { AuditLog.record!(action: "x.y", actor_label: "robot") }.to raise_error(ActiveRecord::RecordInvalid)
  end

  it "rejects an unknown visibility" do
    expect { AuditLog.record!(action: "x.y", visibility: "public") }.to raise_error(ActiveRecord::RecordInvalid)
  end

  it "enforces the actor label and visibility in the database" do
    log = AuditLog.record!(action: "x.y")

    expect { AuditLog.where(id: log.id).update_all(visibility: "public") }.to raise_error(ActiveRecord::StatementInvalid)
    expect { AuditLog.where(id: log.id).update_all(actor_label: "robot") }.to raise_error(ActiveRecord::StatementInvalid)
  end

  it "cannot be updated once persisted" do
    log = AuditLog.record!(action: "x.y")

    expect { log.update!(action: "changed") }.to raise_error(ActiveRecord::ReadOnlyRecord)
  end

  it "cannot be destroyed once persisted" do
    log = AuditLog.record!(action: "x.y")

    expect { log.destroy }.to raise_error(ActiveRecord::ReadOnlyRecord)
  end
end
