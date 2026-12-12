require "rails_helper"

RSpec.describe Proposal do
  def errors_on(attribute, **attributes)
    proposal = build(:proposal, **attributes)
    proposal.valid?
    proposal.errors[attribute]
  end

  def line(quantity, unit_amount) = { quantity: quantity, unit_amount: unit_amount }

  describe ".draft_for" do
    it "addresses a lead's draft to the lead's contact, in the currency of the lead's country" do
      lead = create(:lead, contact_name: "Jordan Lee", email: "jordan@example.test", country: "NZ")

      draft = described_class.draft_for(lead, created_by: world.admin)

      expect(draft).to be_new_record
      expect(draft).to have_attributes(lead: lead, client_organization: nil, recipient_name: "Jordan Lee",
                                       recipient_email: "jordan@example.test", currency: "NZD", created_by: world.admin,
                                       status: "draft", title: nil, billing_model: nil, tax_rate_bps: nil)
      expect(described_class.draft_for(create(:lead, country: "US"), created_by: world.admin).currency).to eq("USD")
    end

    it "starts an organisation's draft in its default currency with no recipient" do
      organization = create(:client_organization, country: "NZ", default_currency: "USD")

      draft = described_class.draft_for(organization, created_by: world.staff_leads)

      expect(draft).to have_attributes(client_organization: organization, lead: nil, recipient_name: nil, recipient_email: nil,
                                       currency: "USD", created_by: world.staff_leads)
    end

    it "refuses anything but a lead or an organisation" do
      expect { described_class.draft_for(world.admin, created_by: world.admin) }.to raise_error(ArgumentError)
    end
  end

  describe "validation" do
    it "accepts a complete draft" do
      expect(build(:proposal)).to be_valid
      expect(build(:proposal, :for_organization)).to be_valid
    end

    it "needs a title, recipient, billing model and currency" do
      proposal = described_class.new(lead: create(:lead), created_by: world.admin)

      expect(proposal).not_to be_valid
      expect(proposal.errors.full_messages).to include("Title can't be blank", "Recipient name can't be blank",
                                                       "Recipient email can't be blank", "Billing model can't be blank",
                                                       "Currency must be NZD or USD")
    end

    it "needs a lead or a client" do
      expect(errors_on(:base, lead: nil)).to include("A proposal needs a lead or a client.")
    end

    it "checks the recipient email and stores it lowercased" do
      expect(errors_on(:recipient_email, recipient_email: "not an email")).to include("is invalid")
      expect(build(:proposal, recipient_email: " Jordan@Example.TEST ").recipient_email).to eq("jordan@example.test")
    end

    it "accepts only the three billing models and the two currencies" do
      expect(errors_on(:billing_model, billing_model: "barter")).to include("is not included in the list")
      expect(errors_on(:currency, currency: "AUD")).to eq([ "must be NZD or USD" ])
      Proposal::BILLING_MODELS.each { expect(build(:proposal, billing_model: it)).to be_valid }
    end

    it "limits the lengths of its text" do
      expect(errors_on(:title, title: "a" * 151)).to be_present
      expect(errors_on(:recipient_name, recipient_name: "a" * 101)).to be_present
      expect(errors_on(:scope, scope: "a" * 10_001)).to be_present
      expect(errors_on(:payment_terms, payment_terms: "a" * 10_001)).to be_present
      expect(errors_on(:terms_and_conditions, terms_and_conditions: "a" * 20_000)).to be_empty
      expect(errors_on(:terms_and_conditions, terms_and_conditions: "a" * 20_001)).to be_present
    end

    it "strips text, removes NUL characters and stores blank optional text as nothing" do
      proposal = build(:proposal, title: "  Clinic\0 app ", scope: "  ", deliverables: " Booking\0 site ", timeline: "")

      expect(proposal).to have_attributes(title: "Clinic app", scope: nil, deliverables: "Booking site", timeline: nil)
    end

    it "accepts expiry dates from year 1 to 9999 only" do
      expect(errors_on(:expires_on, expires_on: Date.new(10_000, 1, 1))).to eq([ "must be a real date" ])
      expect(errors_on(:expires_on, expires_on: Date.new(9999, 12, 31))).to be_empty
      expect(errors_on(:expires_on, expires_on: nil)).to be_empty
    end
  end

  describe "tax rate" do
    it "reads a percentage with up to two decimals as exact basis points" do
      { "15" => 1500, "12.5" => 1250, "15.25" => 1525, "0" => 0, "100" => 10_000, "0.01" => 1, " 9 " => 900 }.each do |text, bps|
        expect(build(:proposal, tax_rate_percent: text, tax_label: "GST").tax_rate_bps).to eq(bps)
      end
      expect(build(:proposal, tax_rate_percent: "").tax_rate_bps).to be_nil
    end

    it "refuses anything else, keeping the text typed" do
      [ "100.01", "-1", "abc", "15.255", "1000", "15%" ].each do |text|
        proposal = build(:proposal, tax_rate_percent: text, tax_label: "GST")

        expect(proposal).not_to be_valid
        expect(proposal.errors[:tax_rate_percent]).to eq([ "must be a percentage from 0 to 100, with at most 2 decimal places" ])
        expect(proposal.tax_rate_percent).to eq(text.strip)
      end
    end

    it "shows a saved rate as a percentage" do
      { 1500 => "15", 1250 => "12.5", 1525 => "15.25", 1505 => "15.05", 0 => "0", 10_000 => "100" }.each do |bps, text|
        expect(described_class.new(tax_rate_bps: bps).tax_rate_percent).to eq(text)
      end
      expect(described_class.new.tax_rate_percent).to be_nil
    end

    it "needs a label exactly when there is a rate, including a zero rate" do
      expect(errors_on(:tax_label, tax_rate_percent: "15", tax_label: "")).to eq([ "is needed with a tax rate" ])
      expect(errors_on(:tax_label, tax_rate_percent: "0", tax_label: "")).to eq([ "is needed with a tax rate" ])
      expect(errors_on(:tax_label, tax_rate_percent: "0", tax_label: "GST 0%")).to be_empty
      expect(errors_on(:tax_label, tax_rate_percent: "", tax_label: "GST")).to eq([ "needs a tax rate" ])
      expect(errors_on(:tax_label, tax_rate_percent: "abc", tax_label: "GST")).to be_empty
      expect(errors_on(:tax_label, tax_rate_percent: "15", tax_label: "a" * 51)).to be_present
    end
  end

  describe "totals" do
    def totals(items, tax_rate_percent: "", tax_label: nil)
      proposal = create(:proposal, items: items, tax_rate_percent: tax_rate_percent, tax_label: tax_label)
      [ proposal.subtotal_cents, proposal.tax_cents, proposal.total_cents ]
    end

    it "adds up the lines, each rounded half up" do
      expect(totals([ line("1.5", "333.33") ])).to eq([ 50_000, 0, 50_000 ])   # 49,999.5
      expect(totals([ line("2.25", "100.01") ])).to eq([ 22_502, 0, 22_502 ])  # 22,502.25
      expect(totals([ line("0.5", "0.01") ])).to eq([ 1, 0, 1 ])               # 0.5
    end

    it "works the tax out per line, rounded half up, not on the subtotal" do
      three_lines = Array.new(3) { line("1", "100.03") }

      # 1,500.45 per line rounds to 1,500; on the subtotal of 30,009 it would be 4,501.
      expect(totals(three_lines, tax_rate_percent: "15", tax_label: "GST")).to eq([ 30_009, 4_500, 34_509 ])
      expect(totals([ line("1", "100.10") ], tax_rate_percent: "15", tax_label: "GST")).to eq([ 10_010, 1_502, 11_512 ]) # 1,501.5
      expect(totals([], tax_rate_percent: "15", tax_label: "GST")).to eq([ 0, 0, 0 ])
      expect(totals([ line("1", "100.00") ], tax_rate_percent: "0", tax_label: "GST 0%")).to eq([ 10_000, 0, 10_000 ])
      expect(totals([ line("1", "100.00") ])).to eq([ 10_000, 0, 10_000 ])
    end

    it "ignores totals given to it and works them out again on every save" do
      proposal = create(:proposal, items: [ line("2", "50.00") ])

      proposal.update!(subtotal_cents: 1, tax_cents: 1, total_cents: 1)

      expect(proposal.reload).to have_attributes(subtotal_cents: 10_000, tax_cents: 0, total_cents: 10_000)
      expect(proposal.proposal_items.first.amount_cents).to eq(10_000)
    end

    it "refuses a total past the storage ceiling" do
      proposal = build(:proposal, items: [ line("1", "1000000000000.00") ], tax_rate_percent: "15", tax_label: "GST")

      expect(proposal).not_to be_valid
      expect(proposal.errors.full_messages).to include("Total is too large")
    end
  end

  describe "lines" do
    it "ignores a completely blank line and numbers the rest in order" do
      proposal = create(:proposal, proposal_items_attributes: [
        { description: "Design", quantity: "1", unit_amount: "10" },
        { description: "", quantity: "", unit_amount: "" },
        { description: "Build", quantity: "2", unit_amount: "20" }
      ])

      expect(proposal.proposal_items.reload.map { [ it.position, it.description ] }).to eq([ [ 1, "Design" ], [ 2, "Build" ] ])
      expect(proposal.total_cents).to eq(5_000)
    end

    it "leaves removed lines out of the totals and renumbers the others" do
      proposal = create(:proposal, items: [ line("1", "10"), line("1", "20"), line("1", "30") ])
      first, second, third = proposal.proposal_items.to_a

      proposal.update_draft(proposal_items_attributes: [ { id: second.id, _destroy: "1" } ])

      expect(proposal.proposal_items.reload).to eq([ first, third ])
      expect(proposal.proposal_items.map(&:position)).to eq([ 1, 2 ])
      expect(proposal.reload.total_cents).to eq(4_000)
    end

    it "marks the proposal updated when only a line changes" do
      proposal = travel_to(1.day.ago) { create(:proposal, items: [ line("1", "10") ]) }

      proposal.update_draft(proposal_items_attributes: [ { id: proposal.proposal_items.first.id, description: "Renamed line" } ])

      expect(proposal.reload.updated_at).to be_within(1.minute).of(Time.current)
    end

    it "reports an invalid line on the proposal and saves nothing" do
      proposal = build(:proposal, items: [ line("1.005", "10") ])

      expect(proposal.save).to be(false)
      expect(proposal.proposal_items.first.errors[:quantity]).to eq([ "can have at most 2 decimal places" ])
      expect(described_class.count).to eq(0)
    end
  end

  describe "#update_draft" do
    it "saves the changes, lines and recalculated totals" do
      proposal = create(:proposal, items: [ line("1", "10") ])
      item = proposal.proposal_items.first

      expect(proposal.update_draft(title: "New title", tax_rate_percent: "15", tax_label: "GST",
                                   proposal_items_attributes: [ { id: item.id, quantity: "3" },
                                                                { description: "Extra", quantity: "1", unit_amount: "5" } ])).to be(true)

      expect(proposal.reload).to have_attributes(title: "New title", tax_rate_bps: 1500, subtotal_cents: 3_500,
                                                 tax_cents: 450 + 75, total_cents: 4_025)
    end

    it "refuses a line belonging to another proposal" do
      proposal = create(:proposal, items: [ line("1", "10") ])
      other = create(:proposal, items: [ line("1", "99") ])

      expect { proposal.update_draft(proposal_items_attributes: [ { id: other.proposal_items.first.id, quantity: "5" } ]) }
        .to raise_error(ActiveRecord::RecordNotFound)
      expect(other.proposal_items.first.reload.quantity).to eq(1)
    end

    it "returns false with errors and saves nothing when invalid" do
      proposal = create(:proposal, title: "Kept")

      expect(proposal.update_draft(title: "")).to be(false)
      expect(proposal.errors[:title]).to include("can't be blank")
      expect(proposal.reload.title).to eq("Kept")
    end
  end

  describe "archived parents" do
    it "refuses drafting or editing for an archived lead" do
      lead = create(:lead)
      proposal = create(:proposal, lead: lead)
      lead.archive!(by: world.admin)

      expect(build(:proposal, lead: lead)).not_to be_valid
      expect(proposal.reload.update_draft(title: "Changed")).to be(false)
      expect(proposal.errors[:base]).to eq([ Proposal::RESTORE_LEAD ])
    end

    it "refuses drafting or editing for an archived organisation, but not an inactive one" do
      organization = create(:client_organization, :archived)
      draft = build(:proposal, :for_organization, client_organization: organization)

      expect(draft).not_to be_valid
      expect(draft.errors[:base]).to eq([ Proposal::RESTORE_CLIENT ])
      expect(build(:proposal, :for_organization, client_organization: create(:client_organization, status: "inactive"))).to be_valid
    end

    it "allows drafts for lost and won leads" do
      expect(build(:proposal, lead: create(:lead, :lost))).to be_valid
      expect(build(:proposal, lead: create(:lead, stage: "won"))).to be_valid
    end

    it "says whether the parent is archived" do
      expect(build(:proposal).party_archived?).to be(false)
      expect(build(:proposal, :for_organization, client_organization: create(:client_organization, :archived)).party_archived?).to be(true)
    end
  end

  describe "database checks" do
    let!(:proposal) { create(:proposal, items: [ line("1", "10") ]) }

    # Each in its own savepoint, so one refusal does not abort the next statement.
    def refused(&block) = expect { Proposal.transaction(requires_new: true, &block) }.to raise_error(ActiveRecord::CheckViolation)

    it "refuses rows the model would never write" do
      refused { proposal.update_columns(lead_id: nil) }
      refused { proposal.update_columns(billing_model: "barter") }
      refused { proposal.update_columns(currency: "AUD") }
      refused { proposal.update_columns(total_cents: -1) }
      refused { proposal.update_columns(tax_rate_bps: 10_001) }
      refused { proposal.update_columns(status: "sent") }
    end

    it "refuses lines with no quantity or a negative unit amount" do
      item = proposal.proposal_items.first

      refused { item.update_columns(quantity: 0) }
      refused { item.update_columns(unit_amount_cents: -1) }
    end

    it "deletes a proposal's lines with it" do
      item = proposal.proposal_items.first

      proposal.delete

      expect(ProposalItem.exists?(item.id)).to be(false)
    end
  end
end
