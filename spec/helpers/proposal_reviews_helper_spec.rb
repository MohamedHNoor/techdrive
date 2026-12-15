require "rails_helper"

RSpec.describe ProposalReviewsHelper, type: :helper do
  describe "#snapshot_quantity" do
    it "prints a stored quantity without trailing zeros, as the PDF does" do
      expect(helper.snapshot_quantity("2.0")).to eq("2")
      expect(helper.snapshot_quantity("1.5")).to eq("1.5")
      expect(helper.snapshot_quantity("1.25")).to eq("1.25")
      expect(helper.snapshot_quantity("10.0")).to eq("10")
    end
  end

  describe "#snapshot_tax_label" do
    it "names the tax with its rate, or says there is none" do
      expect(helper.snapshot_tax_label("tax_rate_bps" => 1500, "tax_label" => "GST")).to eq("GST (15%)")
      expect(helper.snapshot_tax_label("tax_rate_bps" => 1250, "tax_label" => "VAT")).to eq("VAT (12.5%)")
      expect(helper.snapshot_tax_label("tax_rate_bps" => nil, "tax_label" => nil)).to eq("No tax")
    end
  end

  describe "#snapshot_date" do
    it "shows an ISO date as a long date in a <time>, or Not set" do
      expect(helper.snapshot_date("2027-01-14")).to eq('<time datetime="2027-01-14">14 January 2027</time>')
      expect(helper.snapshot_date(nil)).to eq("Not set")
    end
  end
end
