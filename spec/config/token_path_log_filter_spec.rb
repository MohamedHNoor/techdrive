require "rails_helper"

RSpec.describe TokenPathFilteringLogger do
  def started_line(path)
    request = ActionDispatch::Request.new(Rack::MockRequest.env_for(path, "REMOTE_ADDR" => "127.0.0.1"))
    described_class.new(->(_env) { }, []).send(:started_request_message, request)
  end

  it "is the request logger in the middleware stack" do
    expect(Rails.application.middleware.map(&:klass)).to include(described_class)
    expect(Rails.application.middleware.map(&:klass)).not_to include(Rails::Rack::Logger)
  end

  it "keeps the configured log tags, so production lines stay tagged with the request id" do
    logger = Rails.application.middleware.find { it.klass == described_class }

    expect(logger.args).to eq([ Rails.application.config.log_tags ])
  end

  it "hides invitation and password-reset tokens" do
    expect(started_line("/invitations/secret-token")).to include(%("/invitations/[FILTERED]"))
    expect(started_line("/invitations/secret-token")).not_to include("secret-token")
    expect(started_line("/reset-password/secret-token/edit")).to include(%("/reset-password/[FILTERED]/edit"))
  end

  it "hides proposal review tokens" do
    expect(started_line("/proposal_reviews/secret-token")).to include(%("/proposal_reviews/[FILTERED]"))
    expect(started_line("/proposal_reviews/secret-token")).not_to include("secret-token")
  end

  it "hides the token in a proposal decision's path" do
    expect(started_line("/proposal_reviews/secret-token/decision")).to include(%("/proposal_reviews/[FILTERED]/decision"))
    expect(started_line("/proposal_reviews/secret-token/decision")).not_to include("secret-token")
  end

  it "leaves other paths alone" do
    expect(started_line("/admin/staff/123/edit")).to include(%("/admin/staff/123/edit"))
  end
end
