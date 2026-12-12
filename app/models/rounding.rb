# Rounding to whole cents (docs/testing-strategy.md §4.1, "Money maths").
module Rounding
  EXACT = [ Integer, Rational, BigDecimal ].freeze

  # Rounds an exact value to the nearest whole number, halves away from zero
  # (2.5 gives 3, -2.5 gives -3). Floats are refused, never converted, because
  # they cannot hold most cent fractions exactly.
  def self.half_up(value)
    raise ArgumentError, "expected an Integer, Rational or BigDecimal, got #{value.class}" unless EXACT.any? { value.is_a?(it) }

    value.to_r.round(half: :up)
  end
end
