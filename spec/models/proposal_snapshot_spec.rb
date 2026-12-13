require "rails_helper"

RSpec.describe ProposalSnapshot do
  def snapshot_of(proposal) = described_class.build(Proposal.find(proposal.id))

  describe ".build" do
    it "captures every commercial detail of a lead's proposal as plain values" do
      proposal = create(:proposal, lead: create(:lead, company_name: "Kōwhai Ltd", country: "NZ"),
                                   title: "Website rebuild", recipient_name: "Aroha Ngata", recipient_email: "aroha@example.test",
                                   scope: "A new site.", deliverables: "Designs and code.", timeline: "Six weeks.",
                                   payment_terms: "Due in 20 days.", terms_and_conditions: "Standard terms.",
                                   expires_on: Date.new(2027, 2, 28), tax_rate_percent: "15", tax_label: "GST",
                                   items: [ { description: "Design", quantity: "1.5", unit_amount: "1000.00" } ],
                                   milestones: [ { title: "Deposit", percentage: "30", due_on: Date.new(2027, 1, 31) },
                                                 { title: "Launch", description: "Go live.", percentage: "70" } ])

      expect(snapshot_of(proposal)).to eq(
        "number" => nil,
        "title" => "Website rebuild",
        "agency" => { "name" => "TechDrive", "email" => nil, "phone" => nil, "address" => nil },
        "recipient" => { "name" => "Aroha Ngata", "email" => "aroha@example.test" },
        "client" => { "name" => "Kōwhai Ltd", "address_lines" => [], "country" => "New Zealand" },
        "scope" => "A new site.",
        "deliverables" => "Designs and code.",
        "timeline" => "Six weeks.",
        "billing_model" => "fixed_price",
        "currency" => "NZD",
        "items" => [ { "description" => "Design", "quantity" => "1.5", "unit_amount_cents" => 100_000, "amount_cents" => 150_000 } ],
        "subtotal_cents" => 150_000,
        "tax_rate_bps" => 1500,
        "tax_label" => "GST",
        "tax_cents" => 22_500,
        "total_cents" => 172_500,
        "milestone_split" => "percentage",
        "milestones" => [
          { "title" => "Deposit", "description" => nil, "due_on" => "2027-01-31", "percentage_bps" => 3000, "amount_cents" => 51_750 },
          { "title" => "Launch", "description" => "Go live.", "due_on" => nil, "percentage_bps" => 7000, "amount_cents" => 120_750 }
        ],
        "payment_terms" => "Due in 20 days.",
        "terms_and_conditions" => "Standard terms.",
        "expires_on" => "2027-02-28"
      )
    end

    it "leaves the client name empty for a lead with no company" do
      proposal = create(:proposal, lead: create(:lead, company_name: "", country: "US"))

      expect(snapshot_of(proposal)["client"]).to eq("name" => nil, "address_lines" => [], "country" => "United States")
    end

    it "gives an organisation's name, address lines and country, skipping blank parts" do
      organization = create(:client_organization, name: "Acme Ltd", country: "NZ", address_line1: "12 Ponsonby Road",
                                                  address_line2: "", city: "Ponsonby", region: "Auckland", postal_code: "1011")
      proposal = create(:proposal, :for_organization, client_organization: organization)

      expect(snapshot_of(proposal)["client"]).to eq(
        "name" => "Acme Ltd", "address_lines" => [ "12 Ponsonby Road", "Ponsonby, Auckland 1011" ], "country" => "New Zealand"
      )
    end

    it "joins only the address parts an organisation has" do
      only_city = create(:client_organization, city: "Wellington")
      only_postcode = create(:client_organization, region: "", postal_code: "6011")
      no_address = create(:client_organization)

      expect(snapshot_of(create(:proposal, :for_organization, client_organization: only_city))["client"]["address_lines"]).to eq([ "Wellington" ])
      expect(snapshot_of(create(:proposal, :for_organization, client_organization: only_postcode))["client"]["address_lines"]).to eq([ "6011" ])
      expect(snapshot_of(create(:proposal, :for_organization, client_organization: no_address))["client"]["address_lines"]).to eq([])
    end

    it "lists lines in position order with each quantity as a decimal string" do
      proposal = create(:proposal, items: [ { description: "First", quantity: "2" }, { description: "Second", quantity: "0.25" } ])

      expect(snapshot_of(proposal)["items"].map { it.values_at("description", "quantity") })
        .to eq([ [ "First", "2.0" ], [ "Second", "0.25" ] ])
    end

    it "keeps a fixed-amount schedule's amounts with no percentages" do
      proposal = create(:proposal, billing_model: "milestone", milestone_split: "amount", items: [ {} ],
                                   milestones: [ { amount: "400.00" }, { amount: "600.00" } ])

      snapshot = snapshot_of(proposal)

      expect(snapshot["milestone_split"]).to eq("amount")
      expect(snapshot["milestones"].map { it.values_at("percentage_bps", "amount_cents") }).to eq([ [ nil, 40_000 ], [ nil, 60_000 ] ])
    end

    it "has no split, no milestones and no tax when the proposal has none" do
      snapshot = snapshot_of(create(:proposal, items: [ {} ]))

      expect(snapshot).to include("milestone_split" => nil, "milestones" => [], "tax_rate_bps" => nil, "tax_label" => nil,
                                  "tax_cents" => 0, "expires_on" => nil, "scope" => nil)
    end

    it "takes the agency's details from the saved site settings" do
      SiteSetting.create!(agency_name: "TechDrive Studio", contact_email: "hello@example.test", phone: "+64 9 555 0100",
                          address: "1 Queen Street\nAuckland 1010")

      expect(snapshot_of(create(:proposal))["agency"]).to eq(
        "name" => "TechDrive Studio", "email" => "hello@example.test", "phone" => "+64 9 555 0100", "address" => "1 Queen Street\nAuckland 1010"
      )
    end

    it "survives a JSON round trip unchanged" do
      proposal = create(:proposal, :for_organization, expires_on: Date.new(2027, 3, 1), tax_rate_percent: "12.5", tax_label: "VAT",
                                                      items: [ { quantity: "3.75" } ], milestones: [ { percentage: "100", due_on: Date.new(2027, 4, 1) } ])
      snapshot = snapshot_of(proposal)

      expect(JSON.parse(JSON.generate(snapshot))).to eq(snapshot)
    end
  end
  it "carries the number of an issued proposal" do
    proposal = create(:proposal, :issued)

    expect(proposal.snapshot["number"]).to eq(proposal.number).and start_with("PRO-")
    expect(snapshot_of(proposal)["number"]).to eq(proposal.number)
  end

  describe ".digest" do
    it "is the SHA-256 of the snapshot as JSON with sorted keys" do
      expect(described_class.digest({ "b" => 1, "a" => { "d" => [ { "f" => nil, "e" => "x" } ], "c" => "Kōwhai" } }))
        .to eq(Digest::SHA256.hexdigest('{"a":{"c":"Kōwhai","d":[{"e":"x","f":null}]},"b":1}'))
    end

    it "gives the same digest for the stored jsonb copy, which Postgres reorders" do
      proposal = create(:proposal, :issued, title: "Website rebuild", tax_rate_percent: "15", tax_label: "GST",
                                            items: [ { description: "Design", quantity: "1.5", unit_amount: "1000.00" } ],
                                            milestones: [ { title: "Deposit", percentage: "30", due_on: Date.new(2027, 1, 31) },
                                                          { title: "Launch", percentage: "70" } ])
      stored = Proposal.find(proposal.id).snapshot

      expect(stored.keys).not_to eq(proposal.snapshot.keys)
      expect(described_class.digest(stored)).to eq(proposal.snapshot_digest)
      expect(proposal.snapshot_digest).to match(/\A\h{64}\z/)
    end

    it "changes when any value changes" do
      snapshot = create(:proposal, :issued).snapshot

      expect(described_class.digest(snapshot.merge("total_cents" => snapshot["total_cents"] + 1))).not_to eq(described_class.digest(snapshot))
    end
  end
end
