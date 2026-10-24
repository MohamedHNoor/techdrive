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
end
