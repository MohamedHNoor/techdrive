# Preview at http://localhost:3000/rails/mailers/invitation_mailer/staff_invitation
class InvitationMailerPreview < ActionMailer::Preview
  def staff_invitation
    InvitationMailer.staff_invitation(
      User.new(name: "Riley Staff", email_address: "riley@example.test", invitation_sent_at: Time.current),
      invited_by: User.new(name: "Avery Admin")
    )
  end
end
