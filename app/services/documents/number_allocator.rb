module Documents
  # Hands out document numbers (ADR-014): PRO-2026-0001, INV-..., RCT-..., CN-....
  #
  # Call it inside the issuing transaction. The sequence row then stays locked
  # until that transaction ends, so a concurrent issue waits and gets the next
  # number, and a rollback returns the number, so a failed issue leaves no gap.
  class NumberAllocator
    PREFIXES = { "proposal" => "PRO", "invoice" => "INV", "receipt" => "RCT", "credit_note" => "CN" }.freeze
    YEARS = 1000..9999

    # The year defaults to the current one in the app time zone (Pacific/Auckland).
    # Numbers are padded to four digits and widen past 9999; they never wrap.
    def self.call(document_type, year: Time.current.year)
      document_type = document_type.to_s
      raise ArgumentError, "unknown document type #{document_type.inspect}" unless PREFIXES.key?(document_type)
      raise ArgumentError, "year must be an Integer from 1000 to 9999, got #{year.inspect}" unless year.is_a?(Integer) && YEARS.cover?(year)

      DocumentSequence.transaction do
        # SELECT ... FOR UPDATE: a concurrent issuer waits here until this
        # transaction ends, then reads the committed value.
        sequence = DocumentSequence.lock.find_by(document_type:, year:) || begin
          # The first number of a type and year creates its row. A concurrent
          # creator waits on the unique index, then finds and locks that row.
          DocumentSequence.insert({ document_type:, year:, last_value: 0 }, unique_by: %i[ document_type year ])
          DocumentSequence.lock.find_by!(document_type:, year:)
        end
        sequence.update!(last_value: sequence.last_value + 1)
        format("%s-%d-%04d", PREFIXES.fetch(document_type), year, sequence.last_value)
      end
    end
  end
end
