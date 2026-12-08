class InvitationMailer < ApplicationMailer
  def staff_invitation(user, invited_by:)
    @user = user
    @invited_by = invited_by
    @token = user.generate_token_for(:invitation)
    mail subject: "You're invited to TechDrive", to: user.email_address
  end

  # An invitation link while the account is pending, otherwise a notice that
  # the contact can now see the organisation. Subjects are fixed text, so no
  # stored name reaches a header.
  def client_invitation(membership, invited_by:)
    @user = membership.user
    @organization = membership.client_organization
    @invited_by = invited_by
    @token = @user.generate_token_for(:invitation) if @user.invitation_pending?
    subject = @token ? "You're invited to the TechDrive client portal" : "You have new access in the TechDrive client portal"
    mail subject: subject, to: @user.email_address
  end
end
