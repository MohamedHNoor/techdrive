require "rails_helper"

RSpec.describe MoneyHelper, type: :helper do
  describe "#money" do
    {
      [ 125_000, "NZD" ] => "NZD 1,250.00",
      [ 98_000, "USD" ] => "USD 980.00",
      [ 0, "NZD" ] => "NZD 0.00",
      [ 5, "USD" ] => "USD 0.05",
      [ -20_000, "NZD" ] => "-NZD 200.00",
      [ 123_456_789_012, "NZD" ] => "NZD 1,234,567,890.12"
    }.each do |(cents, currency), expected|
      it "formats #{cents} #{currency} as #{expected}" do
        expect(helper.money(cents, currency)).to eq(expected)
      end
    end

    it "refuses cents that are not an Integer" do
      [ nil, 1.5, "100" ].each do |cents|
        expect { helper.money(cents, "NZD") }.to raise_error(ArgumentError)
      end
    end

    it "refuses a currency that is not NZD or USD" do
      [ "EUR", "nzd", nil ].each do |currency|
        expect { helper.money(100, currency) }.to raise_error(ArgumentError)
      end
    end
  end
end
