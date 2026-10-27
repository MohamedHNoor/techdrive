# An image for public content (docs/database-schema.md §3), checked by
# PublicImage. Alt text is required unless the image is decorative.
class MediaAsset < ApplicationRecord
  include PublicImage

  public_image :file, required: true
  belongs_to :uploaded_by, class_name: "User", optional: true

  before_validation { self.alt_text = nil if decorative? }
  normalizes :title, :alt_text, with: ->(value) { value.strip.presence }

  validates :title, presence: true, length: { maximum: 255 }
  validates :alt_text, presence: { message: "can't be blank unless the image is decorative" }, unless: :decorative?
  validates :alt_text, length: { maximum: 250 }

  scope :newest_first, -> { order(created_at: :desc) }
end
