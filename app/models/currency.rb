# The currencies the app handles (ADR-004, A-02). Amounts are integer cents
# beside one of these codes, and amounts in different currencies are never added.
module Currency
  CODES = %w[ NZD USD ].freeze

  # A-03: country decides only the default. New Zealand gives NZD, every other
  # country (or none) gives USD; staff can change it before terms are agreed.
  def self.default_for(country)
    country.to_s.strip.upcase == "NZ" ? "NZD" : "USD"
  end
end
