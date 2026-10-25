require "rails_helper"

# Walks every /admin and /portal route so a new screen cannot ship without its
# area gate (docs/testing-strategy.md §4, docs/authorization.md §8).
RSpec.describe "Route walk", type: :request do
  ROUTE_WALK = Rails.application.routes.routes.filter_map do |route|
    path = route.path.spec.to_s.gsub(/\([^)]*\)/, "")
    next unless path.match?(%r{\A/(admin|portal)(/|\z)}) && route.verb.present?

    [ route.verb.split("|").first.downcase.to_sym, path.gsub(/:\w+/) { SecureRandom.uuid }, route.defaults[:controller] ]
  end.uniq.freeze

  # Mounted apps have no verb and bypass the controllers, so none may sit
  # under an area until it brings its own gate and an entry in this walk.
  MOUNTED_IN_AREAS = Rails.application.routes.routes.select do |route|
    route.verb.blank? && route.path.spec.to_s.match?(%r{\A/(admin|portal)(/|\(|\z)})
  end.map { it.path.spec.to_s }.freeze

  AREA_BASES = { "/admin" => "Admin::BaseController", "/portal" => "Client::BaseController" }.freeze

  it "mounts no app under /admin or /portal" do
    expect(MOUNTED_IN_AREAS).to be_empty
  end

  it "finds the routes to walk" do
    expect(ROUTE_WALK.map { it[1] }).to include("/admin", "/portal")
  end

  # A policy can refuse a request even when a controller skips its area gate,
  # so check the inheritance too: the base carries the gate and the
  # verify_authorized / verify_policy_scoped checks.
  ROUTE_WALK.map { |_verb, path, controller| [ path[%r{\A/(admin|portal)}], controller ] }.uniq.each do |area, controller|
    it "serves #{area} through #{AREA_BASES.fetch(area)} (#{controller})" do
      expect("#{controller}_controller".camelize.constantize).to be < AREA_BASES.fetch(area).constantize
    end
  end

  ROUTE_WALK.each do |verb, path, _controller|
    describe "#{verb.upcase} #{path}" do
      it "sends signed-out visitors to sign in" do
        public_send(verb, path)

        expect(response).to redirect_to(login_path)
      end

      if path.start_with?("/admin")
        it "refuses a client user with 403" do
          sign_in_as(world.acme_owner)

          public_send(verb, path)

          expect(response).to have_http_status(:forbidden)
        end
      else
        it "answers 404 to staff" do
          sign_in_as(world.admin)

          public_send(verb, path)

          expect(response).to have_http_status(:not_found)
        end
      end
    end
  end
end
