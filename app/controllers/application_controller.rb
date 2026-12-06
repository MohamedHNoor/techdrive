class ApplicationController < ActionController::Base
  include Authentication
  include Authorization

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Labels, hints and accessible errors on every form (docs/design-system.md §7).
  default_form_builder TechDriveFormBuilder

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes
end
