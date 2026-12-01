# A link in the public header (docs/database-schema.md §3), in position order.
# Only published links are rendered. Footer links were retired on 2026-12-02.
class NavigationLink < ApplicationRecord
  include Publishable, Positionable

  LOCATIONS = %w[ header ].freeze

  positionable scope: :location

  normalizes :label, :url, with: ->(value) { value.strip }

  validates :location, inclusion: { in: LOCATIONS }
  validates :label, presence: true, length: { maximum: 40 }
  validates :url, presence: true, link_url: true

  scope :for_location, ->(location) { published.where(location:).ordered }
end
