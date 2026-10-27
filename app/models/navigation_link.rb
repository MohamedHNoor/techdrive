# A link in the public header or footer (docs/database-schema.md §3), ordered
# within its location. Only published links are rendered.
class NavigationLink < ApplicationRecord
  include Publishable, Positionable

  LOCATIONS = %w[ header footer ].freeze

  positionable scope: :location

  normalizes :label, :url, with: ->(value) { value.strip }

  validates :location, inclusion: { in: LOCATIONS }
  validates :label, presence: true, length: { maximum: 40 }
  validates :url, presence: true, link_url: true

  scope :for_location, ->(location) { published.where(location:).ordered }
end
