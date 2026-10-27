# Action Text fields for CMS content (ADR-026). Images come only from the media
# library, so rich text may hold neither attachments nor raw <img> tags (which
# Action Text's sanitizer keeps); Action Text sanitizes the HTML whenever it renders.
module CmsRichText
  extend ActiveSupport::Concern

  class_methods do
    def cms_rich_text(name, required: false)
      has_rich_text name

      validates name, presence: true if required
      validate do
        content = public_send(name)&.body
        errors.add(name, "can't contain files or images") if content&.attachments&.any?
        errors.add(name, "can't contain images; use the media library") if content&.fragment&.find_all("img")&.any?
      end
    end
  end
end
