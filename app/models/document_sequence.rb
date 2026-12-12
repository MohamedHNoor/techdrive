# A counter for one document type and year (ADR-014). Only
# Documents::NumberAllocator creates, locks and advances these rows.
class DocumentSequence < ApplicationRecord
  enum :document_type, { proposal: "proposal", invoice: "invoice", receipt: "receipt", credit_note: "credit_note" },
       validate: true
end
