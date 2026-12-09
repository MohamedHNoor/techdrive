# One entry in a lead's activity timeline (docs/database-schema.md §3). Feature
# 18 creates notes only; stage changes, assignment, proposals and conversion
# add their own kinds later. A nil actor means the system did it.
class LeadActivity < ApplicationRecord
  KINDS = %w[ note call email meeting stage_change assignment proposal conversion system ].freeze
  NOTE_LENGTH = 5_000

  belongs_to :lead
  belongs_to :actor, class_name: "User", optional: true

  enum :kind, KINDS.index_by(&:itself), prefix: true, validate: true

  # NUL characters are removed because Postgres refuses them in text.
  normalizes :body, with: ->(value) { value.delete("\0").strip.presence }

  validates :occurred_at, presence: true
  validates :body, presence: true, length: { maximum: NOTE_LENGTH }, if: :kind_note?

  scope :newest_first, -> { order(occurred_at: :desc, created_at: :desc) }
end
