# Real transactions for race specs (docs/testing-strategy.md §4.5).
#
# Tag an example group with the tables it touches, for example
# `concurrency: %w[ document_sequences ]`. Its examples then run without the
# wrapping test transaction, so threads on their own connections see each
# other's commits and wait on each other's locks. The named tables are
# truncated after every example, pass or fail. Don't use SpecWorld records in
# these groups: they would be left behind.
module ConcurrencyTables
  def self.for(example)
    tables = example.metadata[:concurrency]
    tables if tables.is_a?(Array) && tables.any? && tables.all?(String)
  end
end

RSpec.shared_context "real transactions" do
  self.use_transactional_tests = false

  # Checked before the example runs, so a misused tag writes nothing that
  # would outlive it (F-51).
  before do |example|
    ConcurrencyTables.for(example) or
      raise ArgumentError, "Name the tables a :concurrency group touches, e.g. concurrency: %w[ document_sequences ]"
  end

  after do |example|
    tables = ConcurrencyTables.for(example)
    ActiveRecord::Base.connection.truncate_tables(*tables) if tables
  end
end

RSpec.configure do |config|
  config.include_context "real transactions", :concurrency
end
