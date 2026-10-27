# An image for public content (docs/database-schema.md §3). Files live on the
# public storage service; the type is what Active Storage reads from the bytes,
# never the filename. Alt text is required unless the image is decorative.
class MediaAsset < ApplicationRecord
  CONTENT_TYPES = %w[ image/png image/jpeg image/webp image/gif ].freeze
  MAX_FILE_SIZE = 10.megabytes

  has_one_attached :file, service: :local_public
  belongs_to :uploaded_by, class_name: "User", optional: true

  before_validation { self.alt_text = nil if decorative? }
  normalizes :title, :alt_text, with: ->(value) { value.strip.presence }

  validates :title, presence: true, length: { maximum: 255 }
  validates :alt_text, presence: { message: "can't be blank unless the image is decorative" }, unless: :decorative?
  validates :alt_text, length: { maximum: 250 }
  validate :file_is_an_allowed_image

  scope :newest_first, -> { order(created_at: :desc) }

  private
    def file_is_an_allowed_image
      return errors.add(:file, "must be chosen") unless file.attached?

      errors.add(:file, "must be a PNG, JPEG, WebP or GIF image") unless CONTENT_TYPES.include?(new_file_type || file.blob.content_type)
      errors.add(:file, "must be 10 MB or smaller") if file.blob.byte_size > MAX_FILE_SIZE
    end

    # Active Storage trusts the filename and the browser's type when the bytes
    # are not recognised, so a new upload is identified from its bytes alone.
    # Only an uploaded file is accepted: a blob or signed id would let one file
    # be shared, and purged, by two records.
    def new_file_type
      change = attachment_changes["file"] or return
      attachable = change.attachable
      io = attachable.is_a?(Hash) ? attachable[:io] : attachable
      return "unreadable" unless io.respond_to?(:read) && io.respond_to?(:rewind)

      io.rewind
      head = io.read(4096).to_s
      io.rewind
      Marcel::MimeType.for(StringIO.new(head))
    end
end
