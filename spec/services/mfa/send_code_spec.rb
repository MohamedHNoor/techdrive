require "rails_helper"

RSpec.describe Mfa::SendCode do
  let(:session) { create(:session, user: create(:user, :admin, email_address: "avery@example.test")) }

  def sent_code = ActionMailer::Base.deliveries.last.text_part.body.to_s[/\b\d{6}\b/]

  it "emails a 6-digit code at once and stores only its digest" do
    freeze_time

    expect { described_class.call(session) }.to change { ActionMailer::Base.deliveries.size }.by(1)

    mail = ActionMailer::Base.deliveries.last
    expect(mail.to).to eq([ "avery@example.test" ])
    expect(sent_code).to match(/\A\d{6}\z/)
    session.reload
    expect(session).to have_attributes(mfa_code_digest: session.mfa_digest_for(sent_code), mfa_code_sent_at: Time.current,
      mfa_code_attempts: 0)
    expect(session.attributes.values.map(&:to_s)).not_to include(sent_code)
  end

  it "records the send without the code or digest" do
    described_class.call(session)

    audit = AuditLog.where(action: "mfa.code_sent").sole
    expect(audit).to have_attributes(actor: session.user, metadata: { "session_id" => session.id })
    expect(audit.metadata.to_json).not_to include(sent_code, session.reload.mfa_code_digest)
  end

  it "keeps the code out of a debug log (F-18)" do
    io = StringIO.new
    original = ActionMailer::Base.logger
    ActionMailer::Base.logger = ActiveSupport::BroadcastLogger.new(ActiveSupport::Logger.new(io, level: :debug))

    described_class.call(session)

    expect(sent_code).to match(/\A\d{6}\z/)
    expect(io.string).not_to include(sent_code)
  ensure
    ActionMailer::Base.logger = original
  end

  it "replaces the previous code and resets the attempts" do
    allow(SecureRandom).to receive(:random_number).with(1_000_000).and_return(111_111, 222_222)
    described_class.call(session)
    session.update!(mfa_code_attempts: 3)

    described_class.call(session)

    expect(session.reload.mfa_code_attempts).to eq(0)
    expect(session.mfa_code_digest).to eq(session.mfa_digest_for("222222"))
  end
end
