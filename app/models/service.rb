# One of the agency's services (docs/database-schema.md §3), shown at /services
# in display order once published. Drafts may be empty; a published service
# needs a summary and a description.
class Service < ApplicationRecord
  include Publishable, Sluggable, Positionable, PublicImage, CmsRichText

  PRD_SERVICES = [ "Business websites", "Custom web applications", "SaaS development", "E-commerce development",
                   "Client portals and dashboards", "API integrations", "Website maintenance and support" ].freeze

  sluggable from: :name
  public_image :image
  cms_rich_text :description

  attribute :remove_image, :boolean, default: false

  normalizes :name, :summary, with: ->(value) { value.strip }
  normalizes :image_alt, :seo_title, :seo_description, with: ->(value) { value.strip.presence }

  before_validation :drop_image, if: -> { remove_image && attachment_changes["image"].nil? }
  before_validation { self.image_alt = nil unless image.attached? }

  validates :name, presence: true, length: { maximum: 80 }
  validates :summary, length: { maximum: 200 }
  validates :summary, :description, presence: { message: "can't be blank on a published service" }, if: :published?
  validates :image_alt, presence: { message: "can't be blank when there is an image" }, if: -> { image.attached? }
  validates :image_alt, length: { maximum: 250 }
  validates :seo_title, length: { maximum: 70 }
  validates :seo_description, length: { maximum: 160 }

  # The migration creates these; databases built from schema.rb get them here,
  # once: services the agency deleted are not brought back.
  def self.seed_defaults!
    return if exists?

    now = Time.current
    insert_all(PRD_SERVICES.map.with_index(1) do |name, position|
      { name:, slug: name.parameterize, position:, created_at: now, updated_at: now }
    end)
  end

  private
    def drop_image
      self.image = nil
    end
end
