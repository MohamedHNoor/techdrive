# A frequently asked question (docs/database-schema.md §3, P2-11), shown by the
# FAQ page section in display order once published.
class Faq < ApplicationRecord
  include Publishable, Positionable, CmsRichText

  cms_rich_text :answer, required: true

  normalizes :question, with: ->(value) { value.strip }

  validates :question, presence: true, length: { maximum: 200 }
end
