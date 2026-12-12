require "rails_helper"

RSpec.describe Currency do
  it "lists NZD and USD, frozen" do
    expect(Currency::CODES).to eq(%w[ NZD USD ])
    expect(Currency::CODES).to be_frozen
  end

  describe ".default_for" do
    it "gives NZD for New Zealand, however the code is written" do
      expect([ "NZ", "nz", " NZ " ].map { Currency.default_for(it) }).to all(eq("NZD"))
    end

    it "gives USD for every other country, and for none" do
      expect([ "US", "AU", nil, "" ].map { Currency.default_for(it) }).to all(eq("USD"))
    end
  end
end
