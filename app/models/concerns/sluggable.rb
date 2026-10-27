# URL slugs for CMS records: `sluggable from: :title`. A blank slug on create is
# generated from the source and made unique with -2, -3, ...; a slug the admin
# types must already be unique (each table also has a unique index).
module Sluggable
  extend ActiveSupport::Concern

  FORMAT = /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/
  MAX_LENGTH = 100

  class_methods do
    def sluggable(from:)
      normalizes :slug, with: -> { it.strip.downcase }

      validates :slug, presence: true, length: { maximum: MAX_LENGTH }, uniqueness: true
      validates :slug, format: { with: FORMAT, message: "can only use lower-case letters, numbers and single hyphens" }, allow_blank: true

      before_validation(on: :create) { generate_slug(public_send(from)) if slug.blank? }
    end
  end

  private
    def generate_slug(source)
      base = truncate_slug(source.to_s.parameterize)
      return if base.blank?

      candidate = base
      suffix = 1
      while self.class.unscoped.exists?(slug: candidate)
        suffix += 1
        candidate = "#{truncate_slug(base, MAX_LENGTH - suffix.to_s.length - 1)}-#{suffix}"
      end
      self.slug = candidate
    end

    # Cuts at the last hyphen that fits, so words stay whole where possible.
    def truncate_slug(slug, limit = MAX_LENGTH)
      return slug if slug.length <= limit

      cut = slug[0, limit + 1].rindex("-")
      (cut && cut.positive? ? slug[0, cut] : slug[0, limit]).delete_suffix("-")
    end
end
