# An ordered content block on a page. Each kind uses a fixed set of fields
# (KINDS); the others must stay blank so nothing hidden is ever rendered.
class PageSection < ApplicationRecord
  include Publishable, Positionable, CmsRichText

  KINDS = {
    "hero" => %i[ heading subheading cta secondary_cta media_asset ],
    "intro" => %i[ heading body ],
    "highlights" => %i[ heading subheading items ],
    "services" => %i[ heading subheading ],
    "featured_portfolio" => %i[ heading subheading ],
    "process_steps" => %i[ heading subheading items ],
    "reasons" => %i[ heading subheading items ],
    "testimonials" => %i[ heading subheading ],
    "faqs" => %i[ heading subheading ],
    "cta" => %i[ heading body cta ],
    "text" => %i[ heading body ]
  }.freeze
  KIND_LABELS = {
    "hero" => "Hero", "intro" => "Introduction", "highlights" => "Highlights", "services" => "Services",
    "featured_portfolio" => "Featured portfolio", "process_steps" => "Process steps", "reasons" => "Reasons",
    "testimonials" => "Testimonials", "faqs" => "FAQs", "cta" => "Call to action", "text" => "Text"
  }.freeze
  KIND_DESCRIPTIONS = {
    "hero" => "Headline, short text and two buttons. The homepage hero shows the interactive demo; on other pages an image shows on desktop.",
    "intro" => "A heading and a few paragraphs about the agency.",
    "highlights" => "Up to 8 short points with a title and description.",
    "services" => "Lists the published services.",
    "featured_portfolio" => "Shows featured portfolio projects.",
    "process_steps" => "Up to 8 numbered steps of how a project runs.",
    "reasons" => "Up to 8 reasons to work with the agency.",
    "testimonials" => "Shows published testimonials.",
    "faqs" => "Shows published FAQs.",
    "cta" => "A heading, text and one button.",
    "text" => "A heading and formatted text, for legal and general pages."
  }.freeze
  MAX_ITEMS = 8
  CTA_PAIRS = { cta: %i[ cta_label cta_url ], secondary_cta: %i[ secondary_cta_label secondary_cta_url ] }.freeze

  belongs_to :page, inverse_of: :page_sections
  belongs_to :media_asset, optional: true

  positionable scope: :page_id
  cms_rich_text :body

  normalizes :heading, :subheading, :cta_label, :cta_url, :secondary_cta_label, :secondary_cta_url,
             with: ->(value) { value.strip.presence }

  validates :kind, inclusion: { in: KINDS.keys }
  validates :heading, presence: true, unless: -> { kind == "text" }
  validates :heading, length: { maximum: 120 }
  validates :subheading, length: { maximum: 300 }
  validates :cta_label, :secondary_cta_label, length: { maximum: 40 }
  validates :cta_url, :secondary_cta_url, link_url: true
  validates :media_asset, presence: { message: "must be an image from the media library" }, if: :media_asset_id?
  validate :cta_pairs_are_complete
  validate :unused_fields_are_blank
  validate :items_are_valid

  def self.uses?(kind, field) = KINDS.fetch(kind.to_s, []).include?(field)

  def uses?(field) = self.class.uses?(kind, field)
  def kind_label = KIND_LABELS.fetch(kind, kind.to_s.humanize)

  # The form posts MAX_ITEMS fixed rows; fully blank rows are dropped.
  def item_rows=(rows)
    rows = rows.respond_to?(:values) ? rows.values : Array(rows)
    self.items = rows.filter_map do |row|
      title, description = row.to_h.values_at("title", "description").map { it.to_s.strip }
      { "title" => title, "description" => description } if title.present? || description.present?
    end
  end

  def item_rows
    rows = Array(items).select { it.is_a?(Hash) }.first(MAX_ITEMS)
    rows + Array.new(MAX_ITEMS - rows.size) { { "title" => "", "description" => "" } }
  end

  private
    def cta_pairs_are_complete
      CTA_PAIRS.each_value do |label, url|
        errors.add(label, "can't be blank when the button has a link") if public_send(url).present? && public_send(label).blank?
        errors.add(url, "can't be blank when the button has a label") if public_send(label).present? && public_send(url).blank?
      end
    end

    def unused_fields_are_blank
      return unless KINDS.key?(kind)

      errors.add(:subheading, "isn't used by this kind of section") if subheading.present? && !uses?(:subheading)
      CTA_PAIRS.each do |field, columns|
        next if uses?(field)
        columns.each { |column| errors.add(column, "isn't used by this kind of section") if public_send(column).present? }
      end
      errors.add(:media_asset, "isn't used by this kind of section") if media_asset_id.present? && !uses?(:media_asset)
      errors.add(:body, "isn't used by this kind of section") if body&.body.present? && !uses?(:body)
      errors.add(:items, "aren't used by this kind of section") if items.present? && !uses?(:items)
    end

    def items_are_valid
      return if items == [] || !uses?(:items)
      return errors.add(:items, "are not in the expected format") unless items.is_a?(Array) &&
        items.all? { it.is_a?(Hash) && it.keys.sort == %w[ description title ] && it.values.all?(String) }

      errors.add(:items, "can't be more than #{MAX_ITEMS}") if items.size > MAX_ITEMS
      items.each.with_index(1) do |item, number|
        errors.add(:items, "#{number} needs a title") if item["title"].blank?
        errors.add(:items, "#{number} title is too long (maximum is 80 characters)") if item["title"].length > 80
        errors.add(:items, "#{number} description is too long (maximum is 300 characters)") if item["description"].length > 300
      end
    end
end
