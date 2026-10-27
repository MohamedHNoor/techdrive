require "rails_helper"

RSpec.describe SessionCleanupJob, type: :job do
  def session_for(user, last_active_at:, created_at: last_active_at)
    create(:session, user: user, last_active_at: last_active_at, created_at: created_at)
  end

  before { freeze_time }

  it "deletes expired sessions and keeps live ones" do
    admin, staff, client = create(:user, :admin), create(:user, :staff), create(:user, :client)
    expired = [
      session_for(admin, last_active_at: 13.hours.ago),
      session_for(staff, last_active_at: 15.days.ago),
      session_for(client, last_active_at: 1.minute.ago, created_at: 31.days.ago)
    ]
    kept = [
      session_for(admin, last_active_at: 11.hours.ago),
      session_for(staff, last_active_at: 13.hours.ago),
      session_for(client, last_active_at: 13.days.ago, created_at: 29.days.ago)
    ]

    described_class.perform_now

    expect(Session.all).to match_array(kept)
    expect(Session.where(id: expired.map(&:id))).to be_empty
  end

  it "runs the same number of queries however many sessions it checks" do
    count_queries = lambda do
      queries = 0
      counter = ->(*, payload) { queries += 1 unless payload[:name].in?(%w[ SCHEMA TRANSACTION ]) || payload[:cached] }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { described_class.perform_now }
      queries
    end
    make = -> { session_for(create(:user, :staff), last_active_at: 13.hours.ago) }

    make.call
    baseline = count_queries.call
    3.times { make.call }

    expect(count_queries.call).to eq(baseline)
  end

  it "is scheduled daily in production" do
    recurring = YAML.load_file(Rails.root.join("config/recurring.yml"))

    expect(recurring.dig("production", "session_cleanup")).to eq("class" => "SessionCleanupJob", "schedule" => "every day at 3am")
  end
end
