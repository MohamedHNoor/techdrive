# A link the public site renders as an href: a site-relative path ("/services")
# or an https:// address. Refuses protocol-relative, http:, javascript:, mailto:
# and data: URLs, so stored links are always safe to output.
class LinkUrlValidator < ActiveModel::EachValidator
  MAX_LENGTH = 255
  MESSAGE = "must be a path like /services or an https:// address"

  def validate_each(record, attribute, value)
    return if value.blank?

    record.errors.add(attribute, options[:message] || MESSAGE) unless self.class.valid?(value)
  end

  def self.valid?(value)
    url = value.to_s
    return false if url.length > MAX_LENGTH || url.match?(/[\s\\]/)
    return url.start_with?("/") && !url.start_with?("//") if url.start_with?("/")

    uri = URI.parse(url)
    uri.is_a?(URI::HTTPS) && uri.host.present?
  rescue URI::InvalidURIError
    false
  end
end
