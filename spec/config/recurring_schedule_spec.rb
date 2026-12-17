require "rails_helper"
require "fugit" # Solid Queue's schedule parser, loaded only by its scheduler

# config/recurring.yml is read only by Solid Queue's scheduler in production,
# so a typo there would go unnoticed until a job never ran. Solid Queue's own
# task model needs the queue database, which tests don't have, so this checks
# what it checks (SolidQueue::RecurringTask's validations) with the same
# parser: a cron schedule, a class or command, and a class that exists.
RSpec.describe "Recurring schedule" do
  let(:tasks) { YAML.load_file(Rails.root.join("config/recurring.yml"), aliases: true).fetch("production") }

  def schedule(task) = Fugit.parse(task.fetch("schedule"), multi: :fail)

  it "has only valid production tasks" do
    tasks.each do |key, task|
      expect(schedule(task)).to be_a(Fugit::Cron), "#{key} has no cron schedule"
      expect(task.slice("class", "command")).to be_present, "#{key} has no class or command"
      expect(task["class"]&.safe_constantize).to be_present, "#{key} names no job class" if task.key?("class")
    end
  end

  it "expires proposals every day at 00:15 Pacific/Auckland, on the low queue" do
    task = tasks.fetch("proposal_expiry")
    zone = ActiveSupport::TimeZone["Pacific/Auckland"]
    next_run = ->(time) { schedule(task).next_time(time).to_t.in_time_zone(zone) }

    expect(task).to include("class" => "ProposalExpiryJob", "queue" => "low")
    expect(next_run.(zone.local(2026, 12, 15, 23))).to eq(zone.local(2026, 12, 16, 0, 15))
    # Across a daylight-saving change (NZ clocks go back on 5 April 2026) it still runs at 00:15 local time.
    expect(next_run.(zone.local(2026, 4, 5, 12))).to eq(zone.local(2026, 4, 6, 0, 15))
  end
end
