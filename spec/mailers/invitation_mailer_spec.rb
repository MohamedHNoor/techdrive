require "rails_helper"

RSpec.describe InvitationMailer do
  describe ".staff_invitation" do
    let(:admin) { create(:user, :admin, name: "Avery Admin") }
    let(:user) { create(:user, :invited, name: "Riley Staff", email_address: "riley@example.test") }
    let(:mail) { InvitationMailer.staff_invitation(user, invited_by: admin) }

    it "goes to the invitee with a working invitation link in both parts" do
      expect(mail.to).to eq([ "riley@example.test" ])
      expect(mail.subject).to eq("You're invited to Nodeva Digital")

      text_token = mail.text_part.body.to_s[%r{/invitations/([^/\s]+)}, 1]
      html_token = mail.html_part.body.to_s[%r{/invitations/([^/"]+)}, 1]
      expect(User.find_by_token_for(:invitation, text_token)).to eq(user)
      expect(User.find_by_token_for(:invitation, html_token)).to eq(user)
    end

    it "names the invitee, the inviter and the expiry" do
      [ mail.text_part, mail.html_part ].each do |part|
        expect(part.body.to_s).to include("Hello Riley Staff", "Avery Admin has invited you", "expire in 7 days")
      end
    end
  end
end
