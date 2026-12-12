# What the proposal form needs (features 21b and 21c), shared by drafting from
# a lead, drafting from an organisation and editing a draft.
module Admin::ProposalForm
  extend ActiveSupport::Concern

  # Never totals, amounts, percentages as basis points, positions, status,
  # owner or author: the model works those out, and the controller sets the
  # owner and author.
  ATTRIBUTES = [ :title, :recipient_name, :recipient_email, :scope, :deliverables, :timeline, :billing_model, :currency,
                 :tax_rate_percent, :tax_label, :payment_terms, :terms_and_conditions, :expires_on, :milestone_split,
                 { proposal_items_attributes: [ [ :id, :description, :quantity, :unit_amount, :_destroy ] ] },
                 { proposal_milestones_attributes: [ [ :id, :title, :description, :due_on, :percentage, :amount, :_destroy ] ] } ].freeze

  private
    def proposal_params = params.expect(proposal: ATTRIBUTES)

    # The form always has a blank line to fill in; a line left blank is ignored on save.
    def offer_blank_line(proposal)
      proposal.proposal_items.build if proposal.kept_items.empty?
    end
end
