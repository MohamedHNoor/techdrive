require "rails_helper"

RSpec.describe "Public pages", type: :request do
  it "renders the home page when signed out" do
    get root_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Sign in")
  end
end
