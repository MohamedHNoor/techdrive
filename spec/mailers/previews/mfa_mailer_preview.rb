# Preview at http://localhost:3000/rails/mailers/mfa_mailer/code
class MfaMailerPreview < ActionMailer::Preview
  def code
    MfaMailer.code(User.new(name: "Avery Admin", email_address: "admin@example.test"), "482913")
  end
end
