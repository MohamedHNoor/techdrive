require "rails_helper"

RSpec.describe "robots.txt", type: :request do
  it "lets every crawler in and points it at the sitemap on the request host" do
    host! "techdrive.example"
    get robots_path

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("text/plain")
    lines = response.body.lines(chomp: true)
    expect(lines).to include("User-agent: *", "Sitemap: http://techdrive.example/sitemap.xml")
    expect(lines.grep(/\ADisallow:/)).to eq([ "Disallow:" ])
    expect(response.body).not_to include("<")
  end

  it "has no static copy in public/ to shadow the route" do
    expect(Rails.public_path.join("robots.txt")).not_to exist
  end
end
