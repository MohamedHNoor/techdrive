# The commercial details a proposal PDF renders from (ADR-013): a hash with
# string keys and only JSON values, so it survives a JSON round trip unchanged.
# Feature 22a stores it at issue, with its digest, and ProposalPdf can then
# regenerate the same document from the stored copy. Built from the saved
# proposal only.
class ProposalSnapshot
  def self.build(proposal) = new(proposal).to_h

  # The SHA-256 of the snapshot as canonical JSON, with hash keys sorted at
  # every level. Postgres reorders a jsonb value's keys, so the stored copy
  # gives the same digest as the one built at issue.
  def self.digest(snapshot) = Digest::SHA256.hexdigest(JSON.generate(canonical(snapshot)))

  def self.canonical(value)
    case value
    when Hash then value.sort_by { |key, _| key.to_s }.to_h { |key, item| [ key.to_s, canonical(item) ] }
    when Array then value.map { canonical(it) }
    else value
    end
  end
  private_class_method :canonical

  def initialize(proposal)
    @proposal = proposal
  end

  def to_h
    milestones = milestone_rows

    {
      "number" => proposal.number,
      "title" => proposal.title,
      "agency" => agency,
      "recipient" => { "name" => proposal.recipient_name, "email" => proposal.recipient_email },
      "client" => client,
      "scope" => proposal.scope,
      "deliverables" => proposal.deliverables,
      "timeline" => proposal.timeline,
      "billing_model" => proposal.billing_model,
      "currency" => proposal.currency,
      "items" => item_rows,
      "subtotal_cents" => proposal.subtotal_cents,
      "tax_rate_bps" => proposal.tax_rate_bps,
      "tax_label" => proposal.tax_label,
      "tax_cents" => proposal.tax_cents,
      "total_cents" => proposal.total_cents,
      "milestone_split" => (proposal.milestone_split if milestones.any?),
      "milestones" => milestones,
      "payment_terms" => proposal.payment_terms,
      "terms_and_conditions" => proposal.terms_and_conditions,
      "expires_on" => proposal.expires_on&.iso8601
    }
  end

  private
    attr_reader :proposal

    def agency
      setting = SiteSetting.current
      { "name" => setting.agency_name, "email" => setting.contact_email.presence,
        "phone" => setting.phone.presence, "address" => setting.address.presence }
    end

    def client
      if (lead = proposal.lead)
        { "name" => lead.company_name, "address_lines" => [], "country" => Country.name_for(lead.country) }
      else
        organization = proposal.client_organization
        { "name" => organization.name, "address_lines" => address_lines(organization),
          "country" => Country.name_for(organization.country) }
      end
    end

    # "12 Ponsonby Road", then "Ponsonby, Auckland 1011", skipping blank parts.
    def address_lines(organization)
      locality = [ [ organization.city, organization.region ].compact_blank.join(", "), organization.postal_code ]
      [ organization.address_line1, organization.address_line2, locality.compact_blank.join(" ") ].compact_blank
    end

    def item_rows
      proposal.proposal_items.map do |item|
        { "description" => item.description, "quantity" => item.quantity.to_s("F"),
          "unit_amount_cents" => item.unit_amount_cents, "amount_cents" => item.amount_cents }
      end
    end

    def milestone_rows
      proposal.proposal_milestones.map do |milestone|
        { "title" => milestone.title, "description" => milestone.description, "due_on" => milestone.due_on&.iso8601,
          "percentage_bps" => milestone.percentage_bps, "amount_cents" => milestone.amount_cents }
      end
    end
end
