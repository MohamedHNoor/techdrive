require "rails_helper"

RSpec.describe DocumentSequence do
  it "accepts the four document types" do
    %w[ proposal invoice receipt credit_note ].each do |type|
      expect(DocumentSequence.new(document_type: type, year: 2026)).to be_valid
    end
  end

  it "refuses an unknown document type" do
    sequence = DocumentSequence.new(document_type: "quote", year: 2026)

    expect(sequence).not_to be_valid
    expect(sequence.errors[:document_type]).to be_present
  end

  it "has a database check that refuses an unknown document type" do
    expect {
      DocumentSequence.insert_all([ { document_type: "quote", year: 2026, last_value: 0 } ])
    }.to raise_error(ActiveRecord::StatementInvalid, /document_sequences_document_type_check/)
  end

  it "has a unique index on the document type and year" do
    DocumentSequence.create!(document_type: "proposal", year: 2026)

    expect {
      DocumentSequence.insert_all!([ { document_type: "proposal", year: 2026, last_value: 0 } ])
    }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "allows the same document type in another year" do
    DocumentSequence.create!(document_type: "proposal", year: 2026)

    expect(DocumentSequence.new(document_type: "proposal", year: 2027).save).to be(true)
  end
end
