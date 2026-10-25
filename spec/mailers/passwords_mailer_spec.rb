require "rails_helper"

RSpec.describe PasswordsMailer do
  it "sends from MAIL_FROM" do
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("MAIL_FROM", anything).and_return("Nodeva Digital <hello@nodeva.example>")

    expect(PasswordsMailer.reset(create(:user)).from).to eq([ "hello@nodeva.example" ])
  end

  it "falls back to the example.test sender outside production" do
    expect(PasswordsMailer.reset(create(:user))[:from].value).to eq("Nodeva Digital <hello@example.test>")
  end

  describe ".reset" do
    let(:user) { create(:user, name: "Ana Example", email_address: "ana@example.test") }
    let(:mail) { PasswordsMailer.reset(user) }

    it "goes to the user with a reset link carrying a valid token" do
      expect(mail.to).to eq([ "ana@example.test" ])
      expect(mail.subject).to eq("Reset your password")

      token = mail.text_part.body.to_s[%r{/reset-password/([^/\s]+)/edit}, 1]
      expect(User.find_by_password_reset_token(token)).to eq(user)
      html_token = mail.html_part.body.to_s[%r{/reset-password/([^/"]+)/edit}, 1]
      expect(User.find_by_password_reset_token(html_token)).to eq(user)
      expect(mail.html_part.body.to_s).to include("Ana Example")
    end
  end
end
