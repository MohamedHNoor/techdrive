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

  describe "milestone schedule" do
    def schedule(milestones, items: [ line("1", "100.00") ], **attributes)
      proposal = build(:proposal, items: items, milestones: milestones, **attributes)
      proposal.valid?
      proposal
    end

    def amounts(...) = schedule(...).kept_milestones.map(&:amount_cents)
    def percentages(*texts) = texts.map { { percentage: it } }
    def fixed(*texts) = texts.map { { amount: it } }
    def three_lines_with_gst = { items: Array.new(3) { line("1", "100.03") }, tax_rate_percent: "15", tax_label: "GST" }

    it "splits the total, tax included, by percentage, the last milestone taking the remainder" do
      # 34,509 x 30% = 10,352.7 and x 40% = 13,803.6; the last takes 34,509 - 24,157.
      expect(amounts(percentages("30", "40", "30"), **three_lines_with_gst)).to eq([ 10_353, 13_804, 10_352 ])
      expect(amounts(percentages("30", "40", "30"), items: [ line("1", "100.01") ])).to eq([ 3_000, 4_000, 3_001 ])
      expect(amounts(percentages("50", "50"), items: [ line("1", "100.01") ])).to eq([ 5_001, 5_000 ])
      expect(amounts(percentages("33.33", "33.33", "33.34"), items: [ line("1", "1.00") ])).to eq([ 33, 33, 34 ])
      expect(amounts(percentages("100"), items: [])).to eq([ 0 ])
    end

    it "saves a full percentage schedule whose amounts add up to the total" do
      proposal = create(:proposal, milestones: percentages("30", "40", "30"), **three_lines_with_gst)

      expect(proposal.proposal_milestones.reload.map { [ it.position, it.percentage_bps, it.amount_cents ] })
        .to eq([ [ 1, 3_000, 10_353 ], [ 2, 4_000, 13_804 ], [ 3, 3_000, 10_352 ] ])
      expect(proposal.proposal_milestones.sum(:amount_cents)).to eq(proposal.total_cents)
      expect(proposal.reload.milestone_split).to eq("percentage")
    end

    it "refuses percentages that don't add up to 100%, saying what they add up to" do
      expect(schedule(percentages("30", "40")).errors.full_messages)
        .to include("Milestone percentages must add up to 100%. They add up to 70%.")
      expect(schedule(percentages("60", "60")).errors.full_messages)
        .to include("Milestone percentages must add up to 100%. They add up to 120%.")
      expect(schedule(percentages("33.33", "33.33", "33.33")).errors.full_messages)
        .to include("Milestone percentages must add up to 100%. They add up to 99.99%.")
      # Each still previews its own share, with no remainder.
      expect(amounts(percentages("30", "40"))).to eq([ 3_000, 4_000 ])
    end

    it "refuses a total too small to split rather than storing a negative amount" do
      # 3 cents x 16.67% rounds up to 1 four times, which leaves -1 for the last.
      proposal = schedule(percentages("16.67", "16.67", "16.67", "16.67", "16.66", "16.66"), items: [ line("1", "0.03") ])

      expect(proposal.errors.full_messages).to include("Milestone percentages can't split a total this small. Use fewer milestones.")
      expect(proposal.save).to be(false)
    end

    it "splits by fixed amounts that must add up to exactly the total, keeping no percentage" do
      proposal = create(:proposal, milestone_split: "amount", milestones: fixed("100.00", "245.09"), **three_lines_with_gst)

      expect(proposal.proposal_milestones.reload.map { [ it.percentage_bps, it.amount_cents ] }).to eq([ [ nil, 10_000 ], [ nil, 24_509 ] ])
      expect(proposal.reload.milestone_split).to eq("amount")

      refused = schedule(fixed("100.00", "245.00"), milestone_split: "amount", **three_lines_with_gst)
      expect(refused.errors.full_messages).to include("Milestone amounts must add up to the proposal total.")
    end

    it "reports an invalid milestone once, not as a wrong sum too" do
      proposal = schedule(percentages("30", "abc"))

      expect(proposal.errors.attribute_names).not_to include(:milestone_percentages)
      expect(proposal.kept_milestones.last.errors[:percentage]).to be_present
      expect(schedule(fixed("10", ""), milestone_split: "amount").errors.attribute_names).not_to include(:milestone_amounts)
    end

    it "accepts only the two ways of splitting" do
      expect(schedule([], milestone_split: "barter").errors.full_messages).to include("Split by must be Percentage or Fixed amount")
    end

    it "refuses milestones on an hourly proposal, but saves one whose milestones are all removed" do
      expect(schedule(percentages("100"), billing_model: "hourly").errors.full_messages)
        .to include("Billing model can't be Hourly while there are milestones. Remove them, or choose another billing model.")

      proposal = create(:proposal, milestones: percentages("100"))
      expect(proposal.update_draft(billing_model: "hourly",
                                   proposal_milestones_attributes: [ { id: proposal.proposal_milestones.first.id, _destroy: "1" } ])).to be(true)
      expect(proposal.proposal_milestones.reload).to be_empty
    end

    it "works a percentage schedule's amounts out again when the lines change" do
      proposal = create(:proposal, items: [ line("1", "100.00") ], milestones: percentages("50", "50"))

      proposal.update_draft(proposal_items_attributes: [ { id: proposal.proposal_items.first.id, unit_amount: "100.01" } ])

      expect(proposal.proposal_milestones.reload.map(&:amount_cents)).to eq([ 5_001, 5_000 ])
    end

    it "keeps a fixed schedule's amounts, so changed lines must be matched in the same save" do
      proposal = create(:proposal, items: [ line("1", "100.00") ], milestone_split: "amount", milestones: fixed("40", "60"))
      item = proposal.proposal_items.first

      expect(proposal.reload.update_draft(proposal_items_attributes: [ { id: item.id, unit_amount: "120.00" } ])).to be(false)
      expect(proposal.errors.full_messages).to include("Milestone amounts must add up to the proposal total.")

      second = proposal.reload.proposal_milestones.last
      expect(proposal.update_draft(proposal_items_attributes: [ { id: item.id, unit_amount: "120.00" } ],
                                   proposal_milestones_attributes: [ { id: second.id, amount: "80.00" } ])).to be(true)
      expect(proposal.proposal_milestones.reload.map(&:amount_cents)).to eq([ 4_000, 8_000 ])
    end

    it "switches a saved schedule from percentage to fixed amount, clearing its percentages" do
      proposal = create(:proposal, items: [ line("1", "100.00") ], milestones: percentages("30", "70"))
      first, second = proposal.proposal_milestones.to_a

      expect(proposal.update_draft(milestone_split: "amount",
                                   proposal_milestones_attributes: [ { id: first.id, amount: "25.00" },
                                                                     { id: second.id, amount: "75.00" } ])).to be(true)

      expect(proposal.proposal_milestones.reload.map { [ it.percentage_bps, it.amount_cents ] }).to eq([ [ nil, 2_500 ], [ nil, 7_500 ] ])
    end

    it "ignores a completely blank milestone and numbers the rest in form order" do
      proposal = create(:proposal, proposal_milestones_attributes: [
        { title: "Deposit", percentage: "30" },
        { title: "", description: "", due_on: "", percentage: "", amount: "" },
        { title: "Launch", percentage: "70" }
      ])

      expect(proposal.proposal_milestones.reload.map { [ it.position, it.title ] }).to eq([ [ 1, "Deposit" ], [ 2, "Launch" ] ])
    end

    it "renumbers the others when one is removed, the new last taking the remainder" do
      proposal = create(:proposal, items: [ line("1", "100.01") ], milestones: percentages("30", "40", "30"))
      first, second, third = proposal.proposal_milestones.to_a

      proposal.update_draft(proposal_milestones_attributes: [ { id: second.id, _destroy: "1" },
                                                             { id: first.id, percentage: "50" },
                                                             { id: third.id, percentage: "50" } ])

      expect(proposal.proposal_milestones.reload.map { [ it.position, it.amount_cents ] }).to eq([ [ 1, 5_001 ], [ 2, 5_000 ] ])
    end

    it "ignores amounts and positions given to it" do
      proposal = create(:proposal, items: [ line("1", "100.00") ], milestones: percentages("100"))
      milestone = proposal.proposal_milestones.first

      milestone.update!(amount_cents: 1, position: 9)
      proposal.reload.save!

      expect(milestone.reload).to have_attributes(amount_cents: 10_000, position: 1)
    end

    it "marks the proposal updated when only a milestone changes" do
      proposal = travel_to(1.day.ago) { create(:proposal, milestones: percentages("100")) }

      proposal.update_draft(proposal_milestones_attributes: [ { id: proposal.proposal_milestones.first.id, title: "Renamed" } ])

      expect(proposal.reload.updated_at).to be_within(1.minute).of(Time.current)
    end

    it "refuses a milestone belonging to another proposal" do
      proposal = create(:proposal, milestones: percentages("100"))
      other = create(:proposal, milestones: percentages("100"))

      expect { proposal.update_draft(proposal_milestones_attributes: [ { id: other.proposal_milestones.first.id, title: "Taken" } ]) }
        .to raise_error(ActiveRecord::RecordNotFound)
      expect(other.proposal_milestones.first.reload.title).to eq("Milestone 1")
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

  describe "issuing rules" do
    def issue_errors(**attributes)
      proposal = create(:proposal, **attributes)
      proposal.valid?(:issue)
      proposal.errors[:base]
    end

    it "accepts a valid draft with an expiry date and a line" do
      expect(issue_errors(expires_on: Date.current + 1, items: [ line("1", "10") ])).to be_empty
    end

    it "needs an expiry date" do
      expect(issue_errors(expires_on: nil, items: [ line("1", "10") ])).to eq([ Proposal::NEEDS_EXPIRY ])
    end

    it "needs an expiry date of today or later in New Zealand time, and accepts today" do
      # 12:00 UTC on 14 December is 01:00 on 15 December in Auckland (NZDT).
      travel_to Time.utc(2026, 12, 14, 12) do
        expect(issue_errors(expires_on: Date.new(2026, 12, 14), items: [ line("1", "10") ])).to eq([ Proposal::EXPIRY_PASSED ])
        expect(issue_errors(expires_on: Date.new(2026, 12, 15), items: [ line("1", "10") ])).to be_empty
      end
    end

    it "needs at least one line item" do
      expect(issue_errors(expires_on: Date.current, items: [])).to eq([ Proposal::NEEDS_LINE ])
    end

    it "reports every problem at once" do
      expect(issue_errors(expires_on: nil, items: [])).to eq([ Proposal::NEEDS_EXPIRY, Proposal::NEEDS_LINE ])
    end

    it "keeps the draft's own rules, such as an archived lead" do
      proposal = create(:proposal, expires_on: Date.current, items: [ line("1", "10") ])
      proposal.lead.archive!(by: world.admin)

      expect(proposal.reload.valid?(:issue)).to be(false)
      expect(proposal.errors[:base]).to eq([ Proposal::RESTORE_LEAD ])
    end

    it "is checked only when issuing" do
      expect(build(:proposal, expires_on: nil)).to be_valid
    end
  end

  describe "issued proposals" do
    let(:proposal) do
      create(:proposal, :issued, title: "Kept", items: [ line("2", "10") ], milestones: [ { percentage: "40" }, { percentage: "60" } ])
    end

    it "refuses any change to the terms, and leaves the row as it was" do
      expect(proposal.update(title: "Changed")).to be(false)
      expect(proposal.errors[:base]).to eq([ Proposal::ISSUED ])
      expect(proposal.update(total_cents: 1)).to be(false)
      expect(proposal.reload).to have_attributes(title: "Kept", total_cents: 2_000)
    end

    it "refuses update_draft" do
      expect(proposal.update_draft(title: "Changed")).to be(false)
      expect(proposal.errors[:base]).to eq([ Proposal::ISSUED ])
      expect(proposal.reload.title).to eq("Kept")
    end

    it "saves when nothing changed, as attaching the PDF does" do
      expect(proposal.save).to be(true)
    end

    it "stays valid after its lead or client is archived" do
      proposal.lead.archive!(by: world.admin)
      organization_proposal = create(:proposal, :for_organization, :issued)
      organization_proposal.client_organization.archive!

      expect(proposal.reload).to be_valid
      expect(organization_proposal.reload).to be_valid
    end

    it "freezes its lines and milestones" do
      item = proposal.proposal_items.first
      milestone = proposal.proposal_milestones.first

      expect { item.update!(description: "Changed") }.to raise_error(ActiveRecord::ReadOnlyRecord)
      expect { item.destroy }.to raise_error(ActiveRecord::ReadOnlyRecord)
      expect { milestone.update!(title: "Changed") }.to raise_error(ActiveRecord::ReadOnlyRecord)
      expect { milestone.destroy }.to raise_error(ActiveRecord::ReadOnlyRecord)
      expect { proposal.proposal_items.create!(description: "Extra", quantity: "1", unit_amount: "5", position: 2) }
        .to raise_error(ActiveRecord::ReadOnlyRecord)
      expect { proposal.proposal_milestones.create!(title: "Extra", percentage: "10", position: 3, amount_cents: 1) }
        .to raise_error(ActiveRecord::ReadOnlyRecord)
      expect(ProposalItem.find(item.id).description).to eq("Discovery workshop")
    end

    it "leaves a draft's lines and milestones editable" do
      draft = create(:proposal, items: [ line("1", "10") ], milestones: [ { percentage: "100" } ])

      expect(draft.proposal_items.first).not_to be_readonly
      expect(draft.proposal_milestones.first).not_to be_readonly
    end
  end

  describe "review link" do
    before { travel_to Time.zone.local(2026, 12, 15, 10) }

    let(:proposal) { create(:proposal, :issued, expires_on: Date.new(2027, 1, 31)) }
    let(:token) { proposal.generate_token_for(:review) }

    it "opens a sent or viewed proposal" do
      expect(Proposal.find_for_review(token)).to eq(proposal)

      proposal.update!(status: "viewed", first_viewed_at: Time.current)
      expect(Proposal.find_for_review(token)).to eq(proposal)
    end

    it "keeps working after the first view, for a link made while the proposal was sent" do
      token
      proposal.record_first_view

      expect(Proposal.find_for_review(token)).to eq(proposal)
    end

    it "works for 30 days, and not after" do
      token
      travel 30.days - 1.minute
      expect(Proposal.find_for_review(token)).to eq(proposal)

      travel 2.minutes
      expect(Proposal.find_for_review(token)).to be_nil
    end

    it "works up to the end of the expiry date in New Zealand time, when that comes first" do
      soon = create(:proposal, :issued, expires_on: Date.new(2026, 12, 20))
      soon_token = soon.generate_token_for(:review)

      travel_to Time.zone.local(2026, 12, 20, 23, 59)
      expect(Proposal.find_for_review(soon_token)).to eq(soon)

      travel_to Time.zone.local(2026, 12, 21, 0, 0)
      expect(Proposal.find_for_review(soon_token)).to be_nil
    end

    it "refuses a draft, a tampered token, another purpose's token and garbage" do
      draft = create(:proposal)

      expect(Proposal.find_for_review(draft.generate_token_for(:review))).to be_nil
      expect(Proposal.find_for_review("#{token}x")).to be_nil
      expect(Proposal.find_for_review(token.reverse)).to be_nil
      expect(Proposal.find_for_review(create(:user).generate_token_for(:invitation))).to be_nil
      expect(Proposal.find_for_review("not-a-token")).to be_nil
      expect(Proposal.find_for_review("")).to be_nil
    end

    it "refuses a link once the proposal leaves sent and viewed" do
      token
      proposal.update_columns(status: "accepted", accepted_at: Time.current)

      expect(Proposal.find_for_review(token)).to be_nil
    end

    it "refuses a link made before the proposal was rejected" do
      token
      proposal.update_columns(status: "rejected", rejected_at: Time.current)

      expect(Proposal.find_for_review(token)).to be_nil
    end
  end

  describe "#record_first_view" do
    let(:proposal) { create(:proposal, :issued) }

    it "marks a sent proposal viewed once, with the time and one audit entry from the request" do
      freeze_time

      Current.set(ip_address: "203.0.113.7", user_agent: "Browser/1.0", request_id: "req-1") do
        expect { proposal.record_first_view }.to change(AuditLog, :count).by(1)
      end

      expect(proposal.reload).to have_attributes(status: "viewed", first_viewed_at: Time.current)
      expect(AuditLog.last).to have_attributes(action: "proposal.viewed", actor: nil, actor_label: "recipient", auditable: proposal,
                                               client_organization: nil, metadata: { "number" => proposal.number },
                                               user_agent: "Browser/1.0", request_id: "req-1")
      expect(AuditLog.last.ip_address.to_s).to eq("203.0.113.7")
    end

    it "records the client organisation for an organisation's proposal" do
      organization_proposal = create(:proposal, :for_organization, :issued)

      organization_proposal.record_first_view

      expect(AuditLog.last.client_organization).to eq(organization_proposal.client_organization)
    end

    it "changes nothing on a later view" do
      proposal.record_first_view
      first_viewed_at = proposal.reload.first_viewed_at
      travel 1.hour

      expect { proposal.record_first_view }.not_to change(AuditLog, :count)
      expect(proposal.reload.first_viewed_at).to eq(first_viewed_at)
    end

    it "re-checks under the lock, so a stale copy another view already moved changes nothing" do
      stale = Proposal.find(proposal.id)
      proposal.record_first_view

      expect { stale.record_first_view }.not_to change(AuditLog, :count)
      expect(stale.reload.status).to eq("viewed")
    end

    it "leaves a draft alone" do
      draft = create(:proposal)

      expect { draft.record_first_view }.not_to change(AuditLog, :count)
      expect(draft.reload).to have_attributes(status: "draft", first_viewed_at: nil)
    end

    it "keeps a viewed proposal's terms frozen" do
      viewed = create(:proposal, :viewed, title: "Kept")

      expect(viewed.update(title: "Changed")).to be(false)
      expect(viewed.errors[:base]).to eq([ Proposal::ISSUED ])
      expect(viewed.reload.title).to eq("Kept")
    end
  end

  describe "a decided proposal" do
    it "keeps its terms, snapshot and digest as issued, whichever way it was decided" do
      %i[ accepted rejected ].each do |decision|
        decided = create(:proposal, decision, title: "Kept")
        snapshot, digest = decided.snapshot, decided.snapshot_digest

        expect(decided.update(title: "Changed")).to be(false)
        expect(decided.errors[:base]).to eq([ Proposal::ISSUED ])
        expect(decided.reload).to have_attributes(title: "Kept", status: decision.to_s, snapshot:, snapshot_digest: digest)
        expect(decided.proposal_acceptance.decision).to eq(decision.to_s)
      end
    end
  end

  describe "an expired proposal" do
    it "moves from sent or viewed to expired with its time, and keeps its terms as issued" do
      %i[ issued viewed ].each do |state|
        issued = create(:proposal, state, title: "Kept")
        snapshot, digest = issued.snapshot, issued.snapshot_digest

        expect(issued.update(status: "expired", expired_at: Time.current)).to be(true)
        expect(issued.update(title: "Changed")).to be(false)
        expect(issued.errors[:base]).to eq([ Proposal::ISSUED ])
        expect(issued.reload).to have_attributes(title: "Kept", status: "expired", snapshot:, snapshot_digest: digest)
      end
    end
  end

  describe "#revisable?" do
    it "is true for an issued proposal that wasn't accepted" do
      %i[ issued viewed rejected expired ].each do |state|
        expect(create(:proposal, state)).to be_revisable
      end
    end

    it "is false for a draft and an accepted proposal" do
      expect(create(:proposal)).not_to be_revisable
      expect(create(:proposal, :accepted)).not_to be_revisable
    end
  end

  describe "revisions" do
    it "links a revision and the proposal it was copied from, both ways" do
      original = create(:proposal, :rejected)
      revision = create(:proposal, lead: original.lead, revision_of: original)

      expect(original.reload.revision).to eq(revision)
      expect(revision.reload.revision_of).to eq(original)
      expect(create(:proposal).revision).to be_nil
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
      refused { proposal.update_columns(status: "won") }
    end

    it "refuses an issued row without its number, issue time, snapshot or digest" do
      issued = { status: "sent", number: "PRO-2026-0001", issued_at: Time.current, snapshot: { "number" => "PRO-2026-0001" },
                 snapshot_digest: "a" * 64 }

      issued.except(:status).each_key do |column|
        refused { proposal.update_columns(issued.merge(column => nil)) }
      end
      expect { proposal.update_columns(issued) }.not_to raise_error
    end

    it "refuses a viewed row without its first-view time" do
      issued = create(:proposal, :issued)

      refused { issued.update_columns(status: "viewed") }
      expect { issued.update_columns(status: "viewed", first_viewed_at: Time.current) }.not_to raise_error
    end

    it "refuses an accepted or rejected row without its decision time" do
      issued = create(:proposal, :issued)

      refused { issued.update_columns(status: "accepted") }
      refused { issued.update_columns(status: "rejected") }
      expect { issued.update_columns(status: "accepted", accepted_at: Time.current) }.not_to raise_error
      expect { issued.update_columns(status: "rejected", rejected_at: Time.current) }.not_to raise_error
    end

    it "refuses an expired row without its expiry time" do
      issued = create(:proposal, :issued)

      refused { issued.update_columns(status: "expired") }
      expect { issued.update_columns(status: "expired", expired_at: Time.current) }.not_to raise_error
    end

    it "refuses a second revision of one proposal, and a proposal that is its own revision" do
      original = create(:proposal, :rejected)
      create(:proposal, lead: original.lead, revision_of: original)

      other = create(:proposal, lead: original.lead)
      expect { Proposal.transaction(requires_new: true) { other.update_columns(revision_of_id: original.id) } }
        .to raise_error(ActiveRecord::RecordNotUnique)
      refused { proposal.update_columns(revision_of_id: proposal.id) }
    end

    it "refuses a second proposal with the same number" do
      proposal.update_columns(status: "sent", number: "PRO-2026-0001", issued_at: Time.current, snapshot: {}, snapshot_digest: "a" * 64)
      other = create(:proposal)

      expect { other.update_columns(status: "sent", number: "PRO-2026-0001", issued_at: Time.current, snapshot: {}, snapshot_digest: "b" * 64) }
        .to raise_error(ActiveRecord::RecordNotUnique)
    end

    it "refuses lines with no quantity or a negative unit amount" do
      item = proposal.proposal_items.first

      refused { item.update_columns(quantity: 0) }
      refused { item.update_columns(unit_amount_cents: -1) }
    end

    it "refuses milestones with a percentage outside 0.01 to 100 or a negative amount" do
      milestone = create(:proposal, milestones: [ { percentage: "100" } ]).proposal_milestones.first

      refused { milestone.update_columns(percentage_bps: 0) }
      refused { milestone.update_columns(percentage_bps: 10_001) }
      refused { milestone.update_columns(amount_cents: -1) }
      expect { milestone.update_columns(percentage_bps: nil) }.not_to raise_error
    end

    it "deletes a proposal's lines and milestones with it" do
      item = proposal.proposal_items.first
      proposal.update_draft(proposal_milestones_attributes: [ { title: "Deposit", percentage: "100" } ])
      milestone = proposal.proposal_milestones.first

      proposal.delete

      expect(ProposalItem.exists?(item.id)).to be(false)
      expect(ProposalMilestone.exists?(milestone.id)).to be(false)
    end
  end
end
