# The email log (docs/integrations.md §3.2): every tracked email, newest first.
# Read-only, for administrators.
class Admin::EmailDeliveriesController < Admin::BaseController
  # Checked before any lookup, so staff always get 403, never 404.
  before_action { authorize [ :admin, EmailDelivery ] }

  def index
    @deliveries = policy_scope([ :admin, EmailDelivery ]).newest_first
  end
end
