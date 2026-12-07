require "rails_helper"

RSpec.describe EmailDeliveryJob do
  include ActiveJob::TestHelper

  let(:lead) { create(:lead) }
  let(:resend_url) { "https://api.resend.com/emails" }
  let(:json) { { "Content-Type" => "application/json" } }

  def sent_reply(id = SecureRandom.uuid) = { status: 200, body: { id: }.to_json, headers: json }
  def error_reply(status, message = "Resend says no") = { status:, body: { statusCode: status, message:, name: "error" }.to_json, headers: json }

  def queue_email = EnquiryMailer.deliver_tracked_later(:acknowledgement, to: lead.email, record: lead)

  before do
    allow(EnquiryMailer).to receive(:delivery_method).and_return(:resend)
    allow(Resend).to receive(:api_key).and_return("re_test_key")
    allow(Rails.error).to receive(:report).and_call_original
  end

  it "delivers tracked mail" do
    expect(EnquiryMailer.delivery_job).to eq(described_class)
  end

  it "retries a Resend server error and records it until the email goes out" do
    stub_request(:post, resend_url).to_return(error_reply(500, "Internal error"), sent_reply("re_after_retry"))
    delivery = queue_email

    perform_enqueued_jobs
    expect(delivery.reload).to have_attributes(status: "queued", attempts: 1, error_class: "Resend::Error::InternalServerError",
      error_message: "Internal error")
    expect(enqueued_jobs.size).to eq(1)

    perform_enqueued_jobs
    expect(delivery.reload).to have_attributes(status: "sent", attempts: 2, provider_message_id: "re_after_retry",
      error_class: nil, error_message: nil)
    expect(Rails.error).not_to have_received(:report)
  end

  it "fails the email after five timed-out attempts" do
    stub_request(:post, resend_url).to_timeout
    delivery = queue_email

    freeze_time do
      5.times { perform_enqueued_jobs }

      expect(delivery.reload).to have_attributes(status: "failed", attempts: 5, failed_at: Time.current, error_class: "Net::OpenTimeout")
    end
    expect(enqueued_jobs).to be_empty
    expect(Rails.error).to have_received(:report).with(instance_of(Net::OpenTimeout)).once
  end

  [ Net::WriteTimeout, EOFError, Errno::ETIMEDOUT, Errno::EHOSTUNREACH, Errno::ENETUNREACH, Errno::EPIPE ].each do |error|
    it "retries #{error} and sends the email on the next attempt" do
      stub_request(:post, resend_url).to_raise(error).then.to_return(sent_reply)
      delivery = queue_email

      perform_enqueued_jobs
      expect(delivery.reload).to have_attributes(status: "queued", attempts: 1, error_class: error.name)

      perform_enqueued_jobs
      expect(delivery.reload).to have_attributes(status: "sent", attempts: 2, error_class: nil)
    end
  end

  it "retries a rate limit and other server errors" do
    stub_request(:post, resend_url).to_return(error_reply(429), error_reply(503), sent_reply)
    delivery = queue_email

    3.times { perform_enqueued_jobs }

    expect(delivery.reload).to have_attributes(status: "sent", attempts: 3)
  end

  [ [ 422, "Resend::Error::InvalidRequestError" ], [ 404, "Resend::Error::NotFoundError" ], [ 403, "Resend::Error::ClientError" ] ].each do |status, error_class|
    it "fails the email at once when Resend answers #{status}" do
      stub_request(:post, resend_url).to_return(error_reply(status, "The `to` field is invalid."))
      delivery = queue_email

      perform_enqueued_jobs

      expect(delivery.reload).to have_attributes(status: "failed", attempts: 1, error_class:, error_message: "The `to` field is invalid.")
      expect(delivery.failed_at).to be_present
      expect(enqueued_jobs).to be_empty
      expect(Rails.error).to have_received(:report).with(an_instance_of(error_class.constantize)).once
    end
  end

  it "fails the email at once when it cannot be built" do
    allow_any_instance_of(Lead).to receive(:timeline_label).and_raise("template broke")
    delivery = queue_email

    perform_enqueued_jobs

    expect(delivery.reload).to have_attributes(status: "failed", attempts: 0, error_class: "ActionView::Template::Error")
    expect(enqueued_jobs).to be_empty
    expect(a_request(:post, resend_url)).not_to have_been_made
  end

  it "fails the email at once without an API key" do
    allow(Resend).to receive(:api_key).and_return(nil)
    delivery = queue_email

    perform_enqueued_jobs

    expect(delivery.reload).to have_attributes(status: "failed", error_class: "Resend::Error", error_message: "Make sure your API Key is set")
  end

  it "drops the job quietly when its row is gone" do
    queue_email.destroy!

    expect { perform_enqueued_jobs }.not_to raise_error
    expect(a_request(:post, resend_url)).not_to have_been_made
  end

  it "keeps the first 1,000 characters of a long error" do
    stub_request(:post, resend_url).to_return(error_reply(422, "x" * 1_500))
    delivery = queue_email

    perform_enqueued_jobs

    expect(delivery.reload.error_message).to eq("#{"x" * 997}...")
  end
end
