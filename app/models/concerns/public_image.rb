# An image attachment for public content: `public_image :file, required: true`.
# Files live on the public storage service; the type is what the bytes say,
# never the filename or the browser's claim, and only an uploaded file is
# accepted (a blob or signed id would let two records share, and purge, a file).
module PublicImage
  extend ActiveSupport::Concern

  CONTENT_TYPES = %w[ image/png image/jpeg image/webp image/gif ].freeze
  MAX_FILE_SIZE = 10.megabytes
  TYPE_ERROR = "must be a PNG, JPEG, WebP or GIF image".freeze

  class_methods do
    def public_image(name, required: false)
      has_one_attached name, service: :local_public

      # Active Storage looks a string up as a signed blob id while assigning and
      # raises on a forged one, so a string is refused here instead (F-22).
      define_method(:"#{name}=") do |attachable|
        if attachable.is_a?(String) && attachable.present?
          refused_images << name
        else
          refused_images.delete(name)
          super(attachable)
        end
      end

      validate { validate_public_image(name, required:) }
    end
  end

  private
    def refused_images = @refused_images ||= Set.new

    def validate_public_image(name, required:)
      return errors.add(name, TYPE_ERROR) if refused_images.include?(name)

      attachment = public_send(name)
      unless attachment.attached?
        errors.add(name, "must be chosen") if required
        return
      end

      errors.add(name, TYPE_ERROR) unless CONTENT_TYPES.include?(new_image_type(name) || attachment.blob.content_type)
      errors.add(name, "must be 10 MB or smaller") if attachment.blob.byte_size > MAX_FILE_SIZE
    end

    # Active Storage trusts the filename and the browser's type when the bytes
    # are not recognised, so a new upload is identified from its bytes alone.
    def new_image_type(name)
      change = attachment_changes[name.to_s] or return
      attachable = change.attachable
      io = attachable.is_a?(Hash) ? attachable[:io] : attachable
      return "unreadable" unless io.respond_to?(:read) && io.respond_to?(:rewind)

      io.rewind
      head = io.read(4096).to_s
      io.rewind
      Marcel::MimeType.for(StringIO.new(head))
    end
end
