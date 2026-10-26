require "rails_helper"

RSpec.describe Mfa::VerifyCode do
  let(:session) { create(:session, user: create(:user, :admin)) }
  let(:code) { "123456" }

  before do
    allow(SecureRandom).to receive(:random_number).with(1_000_000).and_return(123_456)
    Mfa::SendCode.call(session)
  end

  it "verifies the right code, clears the digest and records it" do
    freeze_time

    expect(described_class.call(session, code)).to eq(:verified)

    expect(session.reload).to have_attributes(mfa_verified_at: Time.current, mfa_code_digest: nil)
    expect(session).not_to be_mfa_pending
    expect(AuditLog.where(action: "mfa.verified").sole.metadata).to eq("session_id" => session.id)
  end

  it "accepts the code with spaces" do
    expect(described_class.call(session, " 123 456 ")).to eq(:verified)
  end

  it "counts a wrong code and records the failure" do
    expect(described_class.call(session, "654321")).to eq(:wrong)

    expect(session.reload.mfa_code_attempts).to eq(1)
    expect(AuditLog.where(action: "mfa.failed").sole.metadata).to eq("session_id" => session.id, "reason" => "wrong", "attempts" => 1)
  end

  it "treats anything that isn't 6 digits as wrong" do
    expect(described_class.call(session, "12345a")).to eq(:wrong)
    expect(described_class.call(session, "")).to eq(:wrong)
  end

  it "refuses a code sent for another session" do
    other = create(:session, user: session.user, mfa_code_digest: session.mfa_digest_for(code), mfa_code_sent_at: Time.current)

    expect(described_class.call(other, code)).to eq(:wrong)
  end

  it "expires the code after #{Session::MFA_CODE_LIFETIME.inspect}" do
    travel Session::MFA_CODE_LIFETIME + 1.second

    expect(described_class.call(session.reload, code)).to eq(:expired)
    expect(AuditLog.where(action: "mfa.failed").sole.metadata["reason"]).to eq("expired")
  end

  it "accepts the code just inside the lifetime" do
    travel Session::MFA_CODE_LIFETIME - 1.second

    expect(described_class.call(session.reload, code)).to eq(:verified)
  end

  it "locks the code after #{Session::MFA_MAX_ATTEMPTS} wrong attempts, even for the right code" do
    Session::MFA_MAX_ATTEMPTS.times { expect(described_class.call(session, "000000")).to eq(:wrong) }

    expect(described_class.call(session, code)).to eq(:locked)
    expect(session.reload.mfa_verified_at).to be_nil
  end

  it "treats a used code as expired" do
    described_class.call(session, code)

    expect(described_class.call(session.reload, code)).to eq(:expired)
  end

  it "makes the old code fail after a new one is sent" do
    allow(SecureRandom).to receive(:random_number).with(1_000_000).and_return(987_654)
    Mfa::SendCode.call(session)

    expect(described_class.call(session.reload, code)).to eq(:wrong)
    expect(described_class.call(session, "987654")).to eq(:verified)
  end

  it "takes a row lock on the session" do
    statements = []
    collector = ->(*, payload) { statements << payload[:sql] }

    ActiveSupport::Notifications.subscribed(collector, "sql.active_record") { described_class.call(session, code) }

    expect(statements).to include(a_string_matching(/FROM "sessions".*FOR UPDATE/m))
  end
end
