module MoneyHelper
  # Formats integer cents with their currency code (docs/design-system.md §7.2):
  # "NZD 1,250.00", or "-NZD 200.00" when negative. Integer maths only, so no
  # float rounding, and plain text, so mail text parts and PDFs can use it too.
  # Bad input raises: an amount must never show without its code.
  def money(cents, currency)
    raise ArgumentError, "cents must be an Integer, got #{cents.class}" unless cents.is_a?(Integer)
    raise ArgumentError, "unknown currency #{currency.inspect}" unless Currency::CODES.include?(currency)

    units, remainder = cents.abs.divmod(100)
    amount = "#{ActiveSupport::NumberHelper.number_to_delimited(units, delimiter: ",")}.#{format("%02d", remainder)}"
    "#{"-" if cents.negative?}#{currency} #{amount}"
  end
end
