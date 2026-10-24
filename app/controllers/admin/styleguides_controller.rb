# Development and test only (see config/routes.rb): every component with sample
# data, for checking in both themes. Feature 6 moves this under
# Admin::BaseController and makes it admin-only.
class Admin::StyleguidesController < ApplicationController
  layout "admin"

  def show
  end
end
