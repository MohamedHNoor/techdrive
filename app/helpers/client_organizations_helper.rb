module ClientOrganizationsHelper
  # A contact's flags as words; owners hold both (docs/authorization.md §2.2).
  def contact_flags(membership)
    flags = [ ("Billing contact" if membership.billing_contact?), ("Approver" if membership.approver?) ].compact
    flags.any? ? flags.to_sentence : "None"
  end

  # Deactivated when either the membership or the account is, otherwise the account's invited or active status.
  def contact_status(membership)
    membership.active? ? membership.user.account_status : "deactivated"
  end

  # The address lines that are present, one per line, or nil when none are.
  def organization_address(organization)
    lines = organization.values_at(:address_line1, :address_line2, :city, :region, :postal_code).compact
    safe_join(lines, tag.br) if lines.any?
  end
end
