# Draft/published state for CMS records. When the table has `published_at`, it
# is set on the change to published and cleared on the change to draft, so it is
# present exactly when the record is published.
module Publishable
  extend ActiveSupport::Concern

  STATUSES = %w[ draft published ].freeze

  included do
    validates :status, inclusion: { in: STATUSES }

    scope :published, -> { where(status: "published") }
    scope :drafts, -> { where(status: "draft") }

    before_save :stamp_published_at, if: -> { will_save_change_to_status? && has_attribute?(:published_at) }
  end

  def published? = status == "published"
  def draft? = status == "draft"

  def publish! = update!(status: "published")
  def unpublish! = update!(status: "draft")

  private
    def stamp_published_at
      self.published_at = published? ? Time.current : nil
    end
end
