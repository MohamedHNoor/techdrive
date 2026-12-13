require "rails_helper"

# Every example renders from a literal snapshot hash, with no database rows,
# because ProposalPdf must draw from the snapshot alone.
RSpec.describe ProposalPdf do
  let(:snapshot) do
    {
      "number" => nil,
      "title" => "Website rebuild",
      "agency" => { "name" => "TechDrive Studio", "email" => "hello@example.test", "phone" => "+64 9 555 0100",
                    "address" => "1 Queen Street\nAuckland 1010" },
      "recipient" => { "name" => "Aroha Ngata", "email" => "aroha@example.test" },
      "client" => { "name" => "Harbour Dental Ltd", "address_lines" => [ "12 Ponsonby Road", "Ponsonby, Auckland 1011" ],
                    "country" => "New Zealand" },
      "scope" => "A new booking site.",
      "deliverables" => "Designs, code and launch.",
      "timeline" => "Six weeks from the deposit.",
      "billing_model" => "fixed_price",
      "currency" => "NZD",
      "items" => [ { "description" => "Design", "quantity" => "1.5", "unit_amount_cents" => 100_000, "amount_cents" => 150_000 },
                   { "description" => "Build", "quantity" => "2.0", "unit_amount_cents" => 250_050, "amount_cents" => 500_100 } ],
      "subtotal_cents" => 650_100,
      "tax_rate_bps" => 1500,
      "tax_label" => "GST",
      "tax_cents" => 97_515,
      "total_cents" => 747_615,
      "milestone_split" => "percentage",
      "milestones" => [
        { "title" => "Deposit", "description" => nil, "due_on" => "2027-01-31", "percentage_bps" => 3000, "amount_cents" => 224_285 },
        { "title" => "Launch", "description" => "When the site goes live.", "due_on" => nil, "percentage_bps" => 7000,
          "amount_cents" => 523_330 }
      ],
      "payment_terms" => "Due within 20 days of each milestone.",
      "terms_and_conditions" => "Our standard terms apply.",
      "expires_on" => "2027-02-28"
    }
  end

  def render(changes = {}) = described_class.new(snapshot.merge(changes)).render

  # pdf-reader lays text out by position, so runs of spaces depend on layout.
  def squished(pdf) = pdf_text(pdf).squish

  describe "#render" do
    it "returns a PDF" do
      expect(render).to start_with("%PDF")
    end

    it "shows the heading, parties, project and terms of a full snapshot" do
      text = squished(render)

      [ "TechDrive Studio", "hello@example.test · +64 9 555 0100", "1 Queen Street", "Auckland 1010", "Draft proposal",
        "Website rebuild", "Prepared for", "Aroha Ngata", "Harbour Dental Ltd", "12 Ponsonby Road", "Ponsonby, Auckland 1011",
        "New Zealand", "aroha@example.test", "Project", "Scope", "A new booking site.", "Deliverables",
        "Designs, code and launch.", "Timeline", "Six weeks from the deposit.", "Commercial terms", "Billing model Fixed price",
        "Currency NZD", "Expiry date 28 February 2027", "Payment terms", "Due within 20 days of each milestone.",
        "Terms and conditions", "Our standard terms apply.", "Draft, not issued" ].each do |expected|
        expect(text).to include(expected)
      end
      expect(text).to match(/Page 1 of \d/)
    end

    it "shows every line, total and milestone" do
      text = squished(render)

      [ "Line items", "Description Quantity Unit amount Amount", "Design 1.5 NZD 1,000.00 NZD 1,500.00",
        "Build 2 NZD 2,500.50 NZD 5,001.00", "Subtotal NZD 6,501.00", "GST (15%) NZD 975.15", "Total NZD 7,476.15",
        "Milestones", "Milestone Due date Percentage Amount", "Deposit 31 January 2027 30% NZD 2,242.85",
        "Launch Not set 70% NZD 5,233.30", "When the site goes live." ].each do |expected|
        expect(text).to include(expected)
      end
    end

    it "leaves out optional fields that are not given" do
      text = squished(render("scope" => nil, "deliverables" => nil, "timeline" => nil, "expires_on" => nil,
                             "payment_terms" => nil, "terms_and_conditions" => nil,
                             "client" => { "name" => nil, "address_lines" => [], "country" => "New Zealand" },
                             "agency" => { "name" => "TechDrive", "email" => nil, "phone" => nil, "address" => nil }))

      expect(text).not_to include("Project", "Scope", "Deliverables", "Timeline", "Expiry date", "Payment terms",
                                  "Terms and conditions", "·")
      expect(text).to include("Commercial terms", "Billing model Fixed price")
    end

    it "says there are no lines yet and still shows the totals" do
      text = squished(render("items" => [], "subtotal_cents" => 0, "tax_rate_bps" => nil, "tax_label" => nil, "tax_cents" => 0,
                             "total_cents" => 0, "milestone_split" => nil, "milestones" => []))

      expect(text).to include("No line items yet.", "Subtotal NZD 0.00", "No tax NZD 0.00", "Total NZD 0.00")
      expect(text).not_to include("Milestones", "Description Quantity")
    end

    it "has no Percentage column for a fixed-amount schedule" do
      text = squished(render("milestone_split" => "amount", "milestones" => [
        { "title" => "Deposit", "description" => nil, "due_on" => nil, "percentage_bps" => nil, "amount_cents" => 747_615 }
      ]))

      expect(text).to include("Milestone Due date Amount", "Deposit Not set NZD 7,476.15")
      expect(text).not_to include("Percentage")
    end

    it "repeats the line items header on every page and numbers the pages" do
      items = Array.new(80) { |index| { "description" => "Line #{index + 1}", "quantity" => "1.0", "unit_amount_cents" => 100, "amount_cents" => 100 } }
      pages = pdf_pages(render("items" => items)).map(&:squish)

      expect(pages.size).to be >= 2
      expect(pages[1]).to include("Description Quantity Unit amount Amount", "Page 2 of #{pages.size}", "Draft, not issued")
      expect(pages.join(" ")).to include("Line 80 1 NZD 1.00 NZD 1.00")
    end

    it "keeps the subtotal, tax and total together on one page" do
      (1..30).each do |count|
        items = Array.new(count) { { "description" => "Line", "quantity" => "1.0", "unit_amount_cents" => 100, "amount_cents" => 100 } }
        page = pdf_pages(render("items" => items)).map(&:squish).find { it.include?("Subtotal") }

        expect(page).to include("GST (15%)", "Total NZD"), "the totals split across pages with #{count} lines"
      end
    end

    it "draws the longest allowed text and the largest amount without wrapping the amount" do
      max = Proposal::MAX_AMOUNT_CENTS
      text = squished(render("title" => "T" * Proposal::TITLE_LENGTH,
                             "items" => [ { "description" => "x" * ProposalItem::DESCRIPTION_LENGTH, "quantity" => "1.0",
                                            "unit_amount_cents" => max, "amount_cents" => max } ],
                             "subtotal_cents" => max, "tax_rate_bps" => nil, "tax_label" => nil, "tax_cents" => 0, "total_cents" => max,
                             "milestones" => [ { "title" => "M" * ProposalMilestone::TITLE_LENGTH,
                                                 "description" => "word " * (ProposalMilestone::DESCRIPTION_LENGTH / 5),
                                                 "due_on" => nil, "percentage_bps" => 10_000, "amount_cents" => max } ]))

      expect(text).to include("Total NZD 1,000,000,000,000.00")
    end

    it "draws every line of a milestone description longer than a page, blank lines included (F-52)" do
      lines = (1..100).map { |number| (number % 10).zero? ? "" : "Note line #{number}" }
      pdf = render("milestone_split" => "amount", "milestones" => [
        { "title" => "Build", "description" => lines.join("\r\n"), "due_on" => nil, "percentage_bps" => nil, "amount_cents" => 747_615 }
      ])
      text_lines = pdf_text(pdf).lines.map(&:squish)

      expect(pdf_pages(pdf).size).to be >= 3
      expected = lines.compact_blank
      expect(text_lines.select { it.start_with?("Note line") }).to eq(expected)
      expect(pdf_pages(pdf).last.squish).to include("Draft, not issued", "Terms and conditions")
    end

    it "draws a crafted multi-line item description or milestone title on one line (F-52)" do
      parts = (1..60).map { "Part #{it}" }
      pdf = render("items" => [ { "description" => parts.join("\n"), "quantity" => "1.0", "unit_amount_cents" => 100, "amount_cents" => 100 } ],
                   "milestones" => [ { "title" => "Deposit\nnow", "description" => nil, "due_on" => nil, "percentage_bps" => 10_000,
                                       "amount_cents" => 747_615 } ])

      # The wrapped description shares its first line with the amounts, so check the parts in order.
      expect(squished(pdf).scan(/Part \d+/)).to eq(parts)
      expect(squished(pdf)).to include("Deposit now")
    end

    it "draws macrons and other Latin letters exactly" do
      text = squished(render("title" => "Ngāti Whātua Ōrākei website", "recipient" => { "name" => "Zoë Tūhoe", "email" => "zoe@example.test" }))

      expect(text).to include("Ngāti Whātua Ōrākei website", "Zoë Tūhoe")
    end

    it "draws text with an emoji without an error" do
      expect(render("title" => "Launch party 🎉")).to start_with("%PDF")
    end

    it "draws markup in user text as literal text" do
      markup = %(<b>bold</b> <link href="https://example.test">x</link>)
      text = squished(render("scope" => markup, "items" => [
        { "description" => markup, "quantity" => "1.0", "unit_amount_cents" => 100, "amount_cents" => 100 }
      ]))

      expect(text.scan(%(<b>bold</b>)).size).to eq(2)
      expect(text).to include(%(<link href="https://example.test">x</link>))
    end

    it "gives the same text from the snapshot and from its JSON round trip" do
      round_tripped = described_class.new(JSON.parse(JSON.generate(snapshot))).render

      expect(pdf_text(round_tripped)).to eq(pdf_text(render))
    end

    it "sets the PDF's Title property to the proposal title" do
      expect(pdf_reader(render("title" => "Ngāti Whātua Ōrākei website")).info[:Title]).to eq("Ngāti Whātua Ōrākei website")
    end

    it "is headed with the number instead of the draft label once it has one" do
      text = squished(render("number" => "P-2027-0001"))

      expect(text).to include("Proposal P-2027-0001")
      expect(text).not_to include("Draft proposal", "Draft, not issued")
    end
  end
end
