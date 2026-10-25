# Preview at http://localhost:3000/rails/mailers/passwords_mailer/reset
class PasswordsMailerPreview < ActionMailer::Preview
  def reset
    PasswordsMailer.reset(User.new(name: "Ana Example", email_address: "ana@example.test", password: "preview-password"))
  end
end
