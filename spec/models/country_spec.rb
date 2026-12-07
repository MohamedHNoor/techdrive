require "rails_helper"

RSpec.describe Country do
  it "lists the 249 ISO 3166-1 alpha-2 codes with unique names" do
    expect(described_class.codes.size).to eq(249)
    expect(described_class.codes).to all(match(/\A[A-Z]{2}\z/))
    expect(described_class::NAMES.values.uniq.size).to eq(249)
    expect(described_class::NAMES).to include("NZ" => "New Zealand", "AU" => "Australia", "US" => "United States",
                                               "GB" => "United Kingdom")
  end

  it "names a code, and nothing for an unknown one" do
    expect(described_class.name_for("NZ")).to eq("New Zealand")
    expect(described_class.name_for("XX")).to be_nil
  end

  it "offers name and code pairs in alphabetical order, ignoring accents" do
    names = described_class.options.map(&:first)

    expect(described_class.options).to include([ "New Zealand", "NZ" ])
    expect(names.first(3)).to eq([ "Afghanistan", "Åland Islands", "Albania" ])
    expect(names.index("Côte d'Ivoire")).to eq(names.index("Costa Rica") + 1)
    expect(names.last).to eq("Zimbabwe")
  end
end
