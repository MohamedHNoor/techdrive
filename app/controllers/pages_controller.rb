class PagesController < ApplicationController
  allow_unauthenticated_access
  layout "public"

  def home
  end
end
