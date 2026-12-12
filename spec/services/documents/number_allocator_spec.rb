require "rails_helper"

RSpec.describe Documents::NumberAllocator do
  def allocate(type = :proposal, year: 2026) = described_class.call(type, year:)

  it "gives a prefix for every document type" do
    expect(described_class::PREFIXES.keys).to eq(DocumentSequence.document_types.keys)
  end

  it "starts each type and year at 0001 and counts up" do
    expect(allocate).to eq("PRO-2026-0001")
    expect(allocate).to eq("PRO-2026-0002")
    expect(DocumentSequence.find_by!(document_type: "proposal", year: 2026).last_value).to eq(2)
  end

  it "counts each document type on its own, with its prefix" do
    allocate(:proposal)

    expect(allocate(:invoice)).to eq("INV-2026-0001")
    expect(allocate("receipt")).to eq("RCT-2026-0001")
    expect(allocate("credit_note")).to eq("CN-2026-0001")
    expect(allocate(:proposal)).to eq("PRO-2026-0002")
  end

  it "counts each year on its own" do
    allocate(:proposal, year: 2026)

    expect(allocate(:proposal, year: 2027)).to eq("PRO-2027-0001")
    expect(allocate(:proposal, year: 2026)).to eq("PRO-2026-0002")
  end

  it "widens the number past 9999 instead of wrapping" do
    DocumentSequence.create!(document_type: "invoice", year: 2026, last_value: 9_998)

    expect(allocate(:invoice)).to eq("INV-2026-9999")
    expect(allocate(:invoice)).to eq("INV-2026-10000")
  end

  it "takes the default year from the current date in Pacific/Auckland" do
    # 11:30 UTC on 31 December is 00:30 on 1 January in Auckland (NZDT, UTC+13).
    travel_to Time.utc(2026, 12, 31, 11, 30) do
      expect(described_class.call(:proposal)).to eq("PRO-2027-0001")
    end
  end

  it "refuses unknown document types before writing anything" do
    [ :quote, "Proposal", nil ].each do |type|
      expect { described_class.call(type, year: 2026) }.to raise_error(ArgumentError, /document type/)
    end
    expect(DocumentSequence.count).to eq(0)
  end

  it "refuses years that are not four-digit Integers before writing anything" do
    [ "2026", 2026.0, 999, 10_000, nil ].each do |year|
      expect { described_class.call(:proposal, year:) }.to raise_error(ArgumentError, /year/)
    end
    expect(DocumentSequence.count).to eq(0)
  end

  it "gives the number back when the issuing transaction rolls back" do
    DocumentSequence.create!(document_type: "proposal", year: 2026, last_value: 4)

    DocumentSequence.transaction(requires_new: true) do
      expect(allocate).to eq("PRO-2026-0005")
      raise ActiveRecord::Rollback
    end

    expect(allocate).to eq("PRO-2026-0005")
  end

  describe "issues at the same moment", concurrency: %w[ document_sequences ] do
    # Thread A takes a number and keeps its transaction open. The other threads
    # then ask for numbers and must wait on A's lock, and on each other's, so
    # each one reads the value committed before it. Without the locks, two of
    # them would read the same value and get the same number.
    def race(followers: 1)
      a_allocated = Queue.new
      a_release = Queue.new
      done = Queue.new
      threads = []

      threads << Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          DocumentSequence.transaction do
            allocate.tap { a_allocated << true; a_release.pop }
          end
        end
      end.tap { it.report_on_exception = false }
      # If A fails before its hand-off, report A's own error instead of waiting forever (F-49).
      a_allocated.pop(timeout: 10) or (threads.first.join(1); raise "thread A did not allocate within 10 seconds")

      followers.times do
        threads << Thread.new do
          ActiveRecord::Base.connection_pool.with_connection do
            DocumentSequence.transaction { allocate }.tap { done << true }
          end
        end.tap { it.report_on_exception = false }
      end

      sleep 0.3 # long enough for the other threads' statements to reach the database
      finished_before_a_committed = !done.empty?
      a_release << true

      numbers = threads.map { |thread| thread.join(10)&.value or raise "thread did not finish" }
      [ numbers.first, numbers.drop(1).sort, finished_before_a_committed ]
    ensure
      a_release << true
      threads.each { it.join(10) }
    end

    it "runs outside a test transaction" do
      expect(ActiveRecord::Base.connection.transaction_open?).to be(false)
      expect(DocumentSequence.count).to eq(0)
    end

    it "makes the second issuer wait and gives it the next number when the year's row exists" do
      expect(DocumentSequence.count).to eq(0)
      DocumentSequence.create!(document_type: "proposal", year: 2026, last_value: 7)

      first, others, finished_early = race

      expect(first).to eq("PRO-2026-0008")
      expect(others).to eq(%w[ PRO-2026-0009 ])
      expect(finished_early).to be(false)
      expect(DocumentSequence.find_by!(document_type: "proposal", year: 2026).last_value).to eq(9)
    end

    it "makes the second issuer wait and gives it the next number for the year's first numbers" do
      expect(DocumentSequence.count).to eq(0)

      first, others, finished_early = race

      expect(first).to eq("PRO-2026-0001")
      expect(others).to eq(%w[ PRO-2026-0002 ])
      expect(finished_early).to be(false)
      expect(DocumentSequence.where(document_type: "proposal", year: 2026).sole.last_value).to eq(2)
    end

    # Two waiting issuers: after the year's first insert, the third waits on the
    # second one's lock, not only on the unique index (F-50).
    it "gives three issuers different consecutive numbers for the year's first numbers" do
      expect(DocumentSequence.count).to eq(0)

      first, others, finished_early = race(followers: 2)

      expect(first).to eq("PRO-2026-0001")
      expect(others).to eq(%w[ PRO-2026-0002 PRO-2026-0003 ])
      expect(finished_early).to be(false)
      expect(DocumentSequence.where(document_type: "proposal", year: 2026).sole.last_value).to eq(3)
    end
  end
end
