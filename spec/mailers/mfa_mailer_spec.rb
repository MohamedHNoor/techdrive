require "rails_helper"

RSpec.describe MfaMailer do
  it "sends the code and its expiry in both parts" do
    mail = MfaMailer.code(build(:user, name: "Avery Admin", email_address: "avery@example.test"), "482913")

    expect(mail.to).to eq([ "avery@example.test" ])
    expect(mail.subject).to eq("Your Nodeva Digital sign-in code")
    [ mail.text_part, mail.html_part ].each do |part|
      expect(part.body.to_s).to include("Hello Avery Admin", "482913", "expires in 10 minutes", "change your password")
    end
  end
end
