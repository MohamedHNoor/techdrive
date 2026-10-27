# CMS screens (docs/authorization.md §3.1): every action is authorized through
# Admin::ContentPolicy before any lookup, so staff without can_manage_content
# always get 403, and records load only through the policy scope.
module ManagesContent
  extend ActiveSupport::Concern

  included do
    before_action { authorize content_model, policy_class: Admin::ContentPolicy }
  end

  private
    def content_scope(model = content_model) = policy_scope(model, policy_scope_class: Admin::ContentPolicy::Scope)

    def find_page(id = params[:page_id]) = content_scope(Page).find(id)
end
