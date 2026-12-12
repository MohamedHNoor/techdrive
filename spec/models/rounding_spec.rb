require "rails_helper"

RSpec.describe Rounding do
  describe ".half_up" do
    it "rounds exact halves away from zero" do
      expect(Rounding.half_up(Rational(5, 2))).to eq(3)
      expect(Rounding.half_up(Rational(-5, 2))).to eq(-3)
      expect(Rounding.half_up(BigDecimal("2.5"))).to eq(3)
    end

    it "rounds values just under a half down" do
      expect(Rounding.half_up(Rational(249_999, 100_000))).to eq(2)
    end

    it "keeps cent fractions exact that a float would lose" do
      # 1.005 as a float is 1.00499999..., so float maths would give 100.
      expect(Rounding.half_up(BigDecimal("1.005") * 100)).to eq(101)
    end

    it "returns Integers unchanged" do
      expect(Rounding.half_up(7)).to eq(7)
      expect(Rounding.half_up(-12)).to eq(-12)
    end

    it "always returns an Integer" do
      expect(Rounding.half_up(BigDecimal("12.4"))).to be_an(Integer)
    end

    it "refuses floats, nil and strings" do
      [ 2.5, nil, "2.5" ].each do |value|
        expect { Rounding.half_up(value) }.to raise_error(ArgumentError)
      end
    end
  end
end
