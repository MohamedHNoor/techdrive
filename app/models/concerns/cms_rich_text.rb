# Action Text fields for CMS content (ADR-026). Images come only from the media
# library, so rich text may not hold attachments; Action Text sanitizes the HTML
# whenever it renders.
module CmsRichText
  extend ActiveSupport::Concern

  class_methods do
    def cms_rich_text(name, required: false)
      has_rich_text name

      validates name, presence: true if required
      validate { errors.add(name, "can't contain files or images") if public_send(name)&.body&.attachments&.any? }
    end
  end
end
