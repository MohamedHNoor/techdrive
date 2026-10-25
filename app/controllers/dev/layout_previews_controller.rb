# Development and test only (see config/routes.rb): shows each layout with
# sample content before authentication and the areas exist.
class Dev::LayoutPreviewsController < ApplicationController
  allow_unauthenticated_access

  LAYOUTS = %w[ public auth admin portal ].freeze

  def show
    @layout = LAYOUTS.find { |name| name == params[:layout] }
    raise ActionController::RoutingError, "Unknown layout preview" unless @layout

    flash.now[:notice] = "This is a preview notice."
    render layout: @layout
  end
end
