# Publish (create) and move to drafts (destroy) for one CMS record. Each real
# change is audited as content.published / content.unpublished; repeating an
# action changes nothing and records nothing.
module PublishesContent
  extend ActiveSupport::Concern

  def create = change_status("published", "content.published", "Published.")
  def destroy = change_status("draft", "content.unpublished", "Moved to drafts.")

  private
    def change_status(status, action, notice)
      record = content_record

      record.with_lock do
        next if record.status == status

        record.update!(status:)
        AuditLog.record!(action:, actor: Current.user, auditable: record, metadata: { type: record.class.name })
      end
      redirect_to content_return_path, notice:, status: :see_other
    end
end
