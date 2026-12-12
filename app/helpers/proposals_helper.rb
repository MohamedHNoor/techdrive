module ProposalsHelper
  # The proposal fields the form shows, which an error summary entry can link to.
  PROPOSAL_FORM_FIELDS = %i[ recipient_name recipient_email title scope deliverables timeline billing_model currency expires_on
                             payment_terms tax_rate_percent tax_label terms_and_conditions ].freeze

  # The form's error summary: the proposal's own errors, then each line's as
  # "Line N: ...", linked to that line's field. Lines are counted as the form
  # shows them (removed ones are hidden) and indexed as fields_for numbers them.
  def proposal_error_items(proposal)
    items = proposal.errors.reject { it.attribute.to_s.start_with?("proposal_items") }.map do |error|
      [ error.full_message, ("#proposal_#{error.attribute}" if error.attribute.in?(PROPOSAL_FORM_FIELDS)) ]
    end

    number = 0
    proposal.proposal_items.each_with_index do |item, index|
      next if item.marked_for_destruction?

      number += 1
      item.errors.each do |error|
        field = error.attribute == :amount_cents ? :unit_amount : error.attribute
        items << [ "Line #{number}: #{error.full_message}", "#proposal_proposal_items_attributes_#{index}_#{field}" ]
      end
    end
    items
  end

  # Who a proposal is for, linked to their record: a lead's contact, with the
  # company in brackets when there is one, or an organisation's name.
  def proposal_party(proposal)
    if (lead = proposal.lead)
      name = lead.company_name ? "#{lead.contact_name} (#{lead.company_name})" : lead.contact_name
      link_to name, admin_lead_path(lead), class: "link link-hover"
    else
      organization = proposal.client_organization
      link_to organization.name, admin_client_organization_path(organization), class: "link link-hover"
    end
  end

  # The tax line's label: "GST (15%)", or "No tax" without a rate.
  def proposal_tax_label(proposal)
    proposal.tax_rate_bps ? "#{proposal.tax_label} (#{proposal.tax_rate_percent}%)" : "No tax"
  end

  # A line's quantity without trailing zeros: 1, 1.5, 2.25.
  def proposal_quantity(item)
    number_with_precision(item.quantity, precision: 2, strip_insignificant_zeros: true)
  end
end
