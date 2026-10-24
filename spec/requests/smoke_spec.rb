require "rails_helper"

RSpec.describe "Smoke", type: :request do
  it "reports the app as up" do
    get rails_health_check_path

    expect(response).to have_http_status(:ok)
  end

  it "renders the home page in the application layout" do
    get root_path

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("text/html")
    expect(response.body).to include("<html")
  end

  it "sends an enforced Content Security Policy with a script nonce" do
    get root_path

    policy = response.headers["Content-Security-Policy"]
    expect(policy).to include("script-src 'self' 'nonce-")
    expect(policy).to include("object-src 'none'")
    expect(policy).to include("frame-ancestors 'none'")
    expect(policy).to include("base-uri 'self'")
  end
end
