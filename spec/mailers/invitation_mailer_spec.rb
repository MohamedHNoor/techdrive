require "rails_helper"

RSpec.describe InvitationMailer do
  describe ".staff_invitation" do
    let(:admin) { create(:user, :admin, name: "Avery Admin") }
    let(:user) { create(:user, :invited, name: "Riley Staff", email_address: "riley@example.test") }
    let(:mail) { InvitationMailer.staff_invitation(user, invited_by: admin) }

    it "goes to the invitee with a working invitation link in both parts" do
      expect(mail.to).to eq([ "riley@example.test" ])
      expect(mail.subject).to eq("You're invited to TechDrive")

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

  describe ".client_invitation" do
    let(:admin) { create(:user, :admin, name: "Avery Admin") }
    let(:organization) { create(:client_organization, name: "Smith & <Sons>") }
    let(:membership) { create(:organization_membership, user: user, client_organization: organization) }
    let(:mail) { InvitationMailer.client_invitation(membership, invited_by: admin) }

    context "when the account is pending" do
      let(:user) { create(:user, :invited, name: "Casey Client", email_address: "casey@example.test") }

      it "goes to the contact with a working invitation link in both parts" do
        expect(mail.to).to eq([ "casey@example.test" ])
        expect(mail.subject).to eq("You're invited to the TechDrive client portal")

        text_token = mail.text_part.body.to_s[%r{/invitations/([^/\s]+)}, 1]
        html_token = mail.html_part.body.to_s[%r{/invitations/([^/"]+)}, 1]
        expect(User.find_by_token_for(:invitation, text_token)).to eq(user)
        expect(User.find_by_token_for(:invitation, html_token)).to eq(user)
      end

      it "names the contact, the inviter, the organisation and the expiry" do
        expect(mail.text_part.body.to_s).to include("Hello Casey Client", "Avery Admin has invited you",
          "client portal for Smith & <Sons>", "expire in 7 days")
        expect(mail.html_part.body.to_s).to include("Hello Casey Client", "Avery Admin has invited you",
          "client portal for Smith &amp; &lt;Sons&gt;", "expire in 7 days")
      end
    end

    context "when the account has accepted" do
      let(:user) { create(:user, name: "Casey Client", email_address: "casey@example.test") }

      it "sends an access notice linking to the portal, with no invitation link or expiry" do
        expect(mail.subject).to eq("You have new access in the TechDrive client portal")

        [ mail.text_part, mail.html_part ].each do |part|
          body = part.body.to_s
          expect(body).to include("Hello Casey Client", "Avery Admin has given you access to", "http://example.com/portal")
          expect(body).not_to include("/invitations/", "expire")
        end
        expect(mail.html_part.body.to_s).to include("access to Smith &amp; &lt;Sons&gt;")
      end
    end
  end
end
