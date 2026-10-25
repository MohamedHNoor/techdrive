# Public website: open to everyone (docs/architecture.md §2).
class Public::BaseController < ApplicationController
  allow_unauthenticated_access
  layout "public"
end
