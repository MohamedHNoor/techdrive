# Formatting for values read from a proposal snapshot (feature 22b), the way
# ProposalPdf prints them.
module ProposalReviewsHelper
  # A quantity stored as decimal text, without trailing zeros: 1, 1.5, 2.25.
  def snapshot_quantity(text)
    number_with_precision(BigDecimal(text), precision: 2, strip_insignificant_zeros: true)
  end

  # "GST (15%)", or "No tax" without a rate.
  def snapshot_tax_label(snapshot)
    bps = snapshot["tax_rate_bps"]
    bps ? "#{snapshot["tax_label"]} (#{Proposal.format_basis_points(bps)}%)" : "No tax"
  end

  # A milestone's title, with its description below it as text that keeps its line breaks.
  def snapshot_milestone_title(milestone)
    description = tag.span(milestone["description"], class: "block whitespace-pre-line break-words text-sm font-normal text-base-content/70")
    safe_join([ tag.span(milestone["title"], class: "break-words"), (description if milestone["description"]) ].compact, " ")
  end

  # An ISO 8601 date as a <time> in the long format, or "Not set".
  def snapshot_date(iso_date)
    iso_date ? tag.time(l(Date.iso8601(iso_date), format: :long), datetime: iso_date) : "Not set"
  end
end
