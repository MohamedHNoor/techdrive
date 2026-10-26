class MfaMailer < ApplicationMailer
  def code(user, code)
    @user = user
    @code = code
    mail subject: "Your Nodeva Digital sign-in code", to: user.email_address
  end
end
