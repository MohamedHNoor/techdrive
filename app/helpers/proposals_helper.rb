module ProposalsHelper
  # The proposal fields the form shows, which an error summary entry can link to.
  PROPOSAL_FORM_FIELDS = %i[ recipient_name recipient_email title scope deliverables timeline billing_model currency expires_on
                             payment_terms tax_rate_percent tax_label terms_and_conditions milestone_split ].freeze
  # Errors about the whole schedule link to its Split by field, beside the running sum.
  SCHEDULE_ERRORS = %i[ milestone_percentages milestone_amounts ].freeze
  # The billing models that offer a milestone schedule (ADR-031).
  SCHEDULE_BILLING_MODELS = %w[ fixed_price milestone ].freeze

  # The form's error summary: the proposal's own errors, then each line's as
  # "Line N: ..." and each milestone's as "Milestone N: ...", linked to that
  # row's field. Rows are counted as the form shows them (removed ones are
  # hidden) and indexed as fields_for numbers them.
  def proposal_error_items(proposal)
    items = proposal.errors.reject { it.attribute.to_s.start_with?("proposal_items", "proposal_milestones") }.map do |error|
      field = error.attribute.in?(SCHEDULE_ERRORS) ? :milestone_split : error.attribute
      [ error.full_message, ("#proposal_#{field}" if field.in?(PROPOSAL_FORM_FIELDS)) ]
    end
    items + row_error_items(proposal.proposal_items, "Line", "proposal_items", amount_cents: :unit_amount) +
      row_error_items(proposal.proposal_milestones, "Milestone", "proposal_milestones", percentage_bps: :percentage, amount_cents: :amount)
  end

  # Whether the builder and the preview show the Milestones section: for the
  # billing models that offer a schedule, or whenever there are milestones,
  # so an Hourly draft still shows the ones it must remove.
  def proposal_milestones_shown?(proposal)
    proposal.billing_model.in?(SCHEDULE_BILLING_MODELS) || proposal.kept_milestones.any?
  end

  # The schedule's running sum under the milestones, as the milestones
  # controller also writes it: percentages against 100%, or amounts against
  # the total. Only valid values count. Blank when there are no milestones.
  def proposal_schedule_summary(proposal)
    milestones = proposal.kept_milestones
    return "" if milestones.empty?

    if proposal.milestone_split == "amount"
      currency = proposal.currency.presence_in(Currency::CODES)
      sum = milestones.select(&:amount_given?).sum(&:entered_amount_cents)
      "Amounts add up to #{currency ? money(sum, currency) : "—"}. The total is #{currency ? money(proposal.total_cents, currency) : "—"}."
    else
      sum = milestones.select(&:percentage_given?).sum(&:percentage_bps)
      percent = Proposal.format_basis_points(sum)
      sum == Proposal::FULL_SCHEDULE_BPS ? "Percentages add up to 100%." : "Percentages add up to #{percent}% (100% needed)."
    end
  end

  # Who a proposal is for, as plain text: a lead's contact, with the company
  # in brackets when there is one, or an organisation's name.
  def proposal_party_name(proposal)
    if (lead = proposal.lead)
      lead.company_name ? "#{lead.contact_name} (#{lead.company_name})" : lead.contact_name
    else
      proposal.client_organization.name
    end
  end

  # The same, linked to their record.
  def proposal_party(proposal)
    path = proposal.lead ? admin_lead_path(proposal.lead) : admin_client_organization_path(proposal.client_organization)
    link_to proposal_party_name(proposal), path, class: "link link-hover"
  end

  # The tax line's label: "GST (15%)", or "No tax" without a rate.
  def proposal_tax_label(proposal)
    proposal.tax_rate_bps ? "#{proposal.tax_label} (#{proposal.tax_rate_percent}%)" : "No tax"
  end

  # A milestone's title, with its description below it as text that keeps its line breaks.
  def proposal_milestone_title(milestone)
    description = tag.span(milestone.description, class: "block whitespace-pre-line break-words text-sm font-normal text-base-content/70")
    safe_join([ tag.span(milestone.title, class: "break-words"), (description if milestone.description) ].compact, " ")
  end

  # A milestone's due date as a <time>, or "Not set".
  def proposal_milestone_due(milestone)
    milestone.due_on ? tag.time(l(milestone.due_on, format: :long), datetime: milestone.due_on.iso8601) : "Not set"
  end

  # A line's quantity without trailing zeros: 1, 1.5, 2.25.
  def proposal_quantity(item)
    number_with_precision(item.quantity, precision: 2, strip_insignificant_zeros: true)
  end

  private
    # "<Label> N: <message>" for each shown row's errors, linked to the row's
    # field; `fields` maps stored attributes to the field the form shows.
    def row_error_items(rows, label, association, **fields)
      number = 0
      rows.each_with_index.flat_map do |row, index|
        next [] if row.marked_for_destruction?

        number += 1
        row.errors.map do |error|
          field = fields.fetch(error.attribute, error.attribute)
          [ "#{label} #{number}: #{error.full_message}", "#proposal_#{association}_attributes_#{index}_#{field}" ]
        end
      end
    end
end
