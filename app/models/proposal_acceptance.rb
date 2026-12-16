# The recipient's decision on an issued proposal (OD-06 steps 4 and 5,
# feature 22c): who confirmed it, when, from which address and browser, and
# the digest of the terms they were shown. A click-to-accept record, not an
# electronic signature. Crm::ProposalAcceptance writes it under the proposal's
# lock; a proposal has at most one, and it never changes once written.
class ProposalAcceptance < ApplicationRecord
  belongs_to :proposal

  enum :decision, { accepted: "accepted", rejected: "rejected" }, validate: true

  # The acceptance form's tick box. Not stored: an accepted row exists only
  # once it was ticked.
  attribute :terms_accepted, :boolean

  # NUL characters are removed because Postgres refuses them in text.
  normalizes :signer_name, with: ->(value) { value.delete("\0").strip }
  normalizes :signer_email, with: ->(value) { value.delete("\0").strip.downcase }
  normalizes :reason, with: ->(value) { value.delete("\0").strip.presence }

  validates :signer_name, presence: true, length: { maximum: Proposal::RECIPIENT_NAME_LENGTH }
  validates :signer_email, presence: true, length: { maximum: Proposal::EMAIL_LENGTH }
  validates :signer_email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validates :reason, length: { maximum: Proposal::TEXT_LENGTH }
  validates :reason, absence: true, unless: :rejected?
  # allow_nil is false, so a form that leaves the box out entirely is refused too.
  validates :terms_accepted, acceptance: { accept: true, allow_nil: false, message: "must be ticked to accept the proposal" },
                             if: :accepted?
  validates :snapshot_digest, :decided_at, presence: true

  def readonly? = persisted?
end
