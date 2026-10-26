class InvitationMailer < ApplicationMailer
  def staff_invitation(user, invited_by:)
    @user = user
    @invited_by = invited_by
    @token = user.generate_token_for(:invitation)
    mail subject: "You're invited to Nodeva Digital", to: user.email_address
  end
end
