# Agency details shown on the public site: one row, edited by the administrator
# at /admin/settings (docs/database-schema.md §3). Billing fields arrive with
# feature 35.
class SiteSetting < ApplicationRecord
  SOCIAL_NETWORKS = %w[ linkedin facebook instagram x youtube github ].freeze
  SOCIAL_LABELS = { "linkedin" => "LinkedIn", "facebook" => "Facebook", "instagram" => "Instagram",
                    "x" => "X", "youtube" => "YouTube", "github" => "GitHub" }.freeze
  SOCIAL_FIELDS = SOCIAL_NETWORKS.map { :"social_link_#{it}" }.freeze
  EDITABLE_ATTRIBUTES = %i[ agency_name tagline contact_email phone address footer_text
                            default_seo_title default_seo_description time_zone ].freeze

  normalizes :contact_email, with: ->(email) { email.strip.downcase }

  validates :agency_name, presence: true
  validates :agency_name, :tagline, :contact_email, :phone, :default_seo_title, :default_seo_description, length: { maximum: 255 }
  validates :address, :footer_text, length: { maximum: 2_000 }
  validates :contact_email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validates :time_zone, inclusion: { in: ActiveSupport::TimeZone::MAPPING.values.uniq }
  validate :social_links_are_valid

  # The one row, created on first use. A racing first insert loses to the
  # unique index on `singleton` and reads the winner's row.
  def self.instance
    find_by(singleton: true) || create!(agency_name: "Nodeva Digital")
  rescue ActiveRecord::RecordNotUnique
    find_by!(singleton: true)
  end

  # For reading on public pages without writing: the saved row, or the defaults.
  def self.current = find_by(singleton: true) || new(agency_name: "Nodeva Digital")

  # One URL field per network on the form; blanks are dropped and the stored
  # list keeps network order.
  SOCIAL_NETWORKS.each do |network|
    define_method(:"social_link_#{network}") { social_links_by_network[network] }

    define_method(:"social_link_#{network}=") do |url|
      urls = social_links_by_network.merge(network => url.to_s.strip)
      self.social_links = SOCIAL_NETWORKS.filter_map { |name| { "network" => name, "url" => urls[name] } if urls[name].present? }
    end
  end

  def self.human_attribute_name(attribute, options = {})
    network = attribute.to_s.delete_prefix("social_link_")
    attribute.to_s.start_with?("social_link_") && SOCIAL_LABELS.key?(network) ? SOCIAL_LABELS[network] : super
  end

  private
    def social_links_by_network
      Array(social_links).each_with_object({}) { |link, urls| urls[link["network"]] = link["url"] if link.is_a?(Hash) }
    end

    def social_links_are_valid
      links = social_links
      unless links.is_a?(Array) && links.all? { it.is_a?(Hash) && it.keys.sort == %w[ network url ] && SOCIAL_NETWORKS.include?(it["network"]) }
        return errors.add(:social_links, "are not in the expected format")
      end
      errors.add(:social_links, "list a network more than once") if links.map { it["network"] }.uniq.size < links.size

      links.each do |link|
        errors.add(:"social_link_#{link["network"]}", "must be an https:// address") unless https_url?(link["url"])
      end
    end

    def https_url?(url)
      uri = URI.parse(url.to_s)
      uri.is_a?(URI::HTTPS) && uri.host.present? && url.length <= 255
    rescue URI::InvalidURIError
      false
    end
end
