# Preview at http://localhost:3000/rails/mailers/invitation_mailer
class InvitationMailerPreview < ActionMailer::Preview
  def staff_invitation
    InvitationMailer.staff_invitation(
      User.new(name: "Riley Staff", email_address: "riley@example.test", invitation_sent_at: Time.current),
      invited_by: User.new(name: "Avery Admin")
    )
  end

  def client_invitation
    client_membership(User.new(name: "Casey Client", email_address: "casey@example.test", invitation_sent_at: Time.current))
  end

  def client_access_notice
    client_membership(User.new(name: "Casey Client", email_address: "casey@example.test", invitation_sent_at: 1.week.ago,
      invitation_accepted_at: 1.week.ago))
  end

  private
    def client_membership(user)
      InvitationMailer.client_invitation(
        OrganizationMembership.new(user: user, client_organization: ClientOrganization.new(name: "Acme Ltd")),
        invited_by: User.new(name: "Avery Admin")
      )
    end
end
