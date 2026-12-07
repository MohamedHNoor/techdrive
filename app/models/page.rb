# One of the public site's fixed pages (docs/database-schema.md §3). Pages are
# never created or deleted from the admin and their slugs never change; content
# managers edit the title, SEO fields and sections.
class Page < ApplicationRecord
  include Publishable

  # The home page is a fixed design that uses only its SEO fields; the legal
  # pages render their sections, and the footer always links to them (a draft
  # shows a short notice). Rows left from removed pages (about, process,
  # pricing, contact) stay in the database but are no longer listed or served.
  SYSTEM_PAGES = { "home" => "Home", "privacy" => "Privacy Policy", "terms" => "Terms of Service",
                   "cookies" => "Cookie Policy" }.freeze

  has_many :page_sections, -> { ordered }, dependent: :destroy, inverse_of: :page

  validates :title, presence: true, length: { maximum: 120 }
  validates :seo_title, length: { maximum: 70 }
  validates :seo_description, length: { maximum: 160 }

  scope :in_site_order, -> { in_order_of(:slug, SYSTEM_PAGES.keys) }

  # The migration creates these; databases built from schema.rb (tests, a fresh
  # db:prepare) get them here. Existing rows are left alone.
  def self.ensure_system_pages!
    now = Time.current
    rows = SYSTEM_PAGES.map { |slug, title| { slug:, title:, status: "draft", system: true, created_at: now, updated_at: now } }
    insert_all(rows, unique_by: :slug)
  end
end
