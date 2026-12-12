class CreateDocumentSequences < ActiveRecord::Migration[8.1]
  def change
    # One counter per document type and year (docs/database-schema.md §4,
    # ADR-014). Documents::NumberAllocator creates and locks the rows; nothing
    # else writes them.
    create_table :document_sequences, id: :uuid do |t|
      t.string :document_type, null: false
      t.integer :year, null: false
      t.integer :last_value, null: false, default: 0

      t.timestamps
    end
    add_index :document_sequences, %i[ document_type year ], unique: true

    add_check_constraint :document_sequences, "document_type IN ('proposal', 'invoice', 'receipt', 'credit_note')",
                         name: "document_sequences_document_type_check"
  end
end
