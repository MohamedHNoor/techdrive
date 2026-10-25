require "rails_helper"

RSpec.describe "Admin styleguide", type: :request do
  def html
    Nokogiri::HTML(response.body)
  end

  describe "access" do
    it "redirects signed-out visitors to sign in" do
      get admin_styleguide_path

      expect(response).to redirect_to(login_path)
    end

    it "refuses staff who are not administrators" do
      sign_in_as(create(:user, :staff))

      get admin_styleguide_path

      expect(response).to have_http_status(:forbidden)
    end
  end

  context "as an administrator" do
  before { sign_in_as(create(:user, :admin)) }

  it "shows a section for every component in the admin layout" do
    get admin_styleguide_path

    expect(response).to have_http_status(:ok)
    expect(html.css("h1").map(&:text)).to eq([ "Styleguide" ])
    expect(html.css("main section > h2").map(&:text)).to eq(
      [ "Buttons", "Cards", "Badges", "Status badges", "Alerts", "Breadcrumbs", "Dropdown",
        "Sidebar navigation", "Empty state", "Loading", "Forms", "Toasts", "Modal", "Confirm dialog" ]
    )
    expect(html.css('nav[aria-label="Components"] a').map { |a| a["href"] })
      .to eq(html.css("main section").map { |section| "##{section["id"]}" })
    expect(html.at("aside#app-sidebar a.sidebar-link[aria-current='page']")["title"]).to eq("Dashboard")
  end

  it "renders the sample form with the default builder and no errors" do
    get admin_styleguide_path

    expect(html.at("label[for='sample_name']").text).to eq("Full name")
    expect(html.at("#sample_name")["aria-describedby"]).to eq("sample_name_hint")
    expect(html.at("[role=alert][autofocus]")).to be_nil
  end

  describe "demo flash messages" do
    def live_toasts
      html.css(".toast [data-controller=toast]").map { |toast| [ toast["role"], toast.text.strip ] }
    end

    it "shows a live notice and alert for demo=toasts" do
      get admin_styleguide_path(demo: "toasts")

      expect(live_toasts).to eq([ [ "status", "Sample notice: your changes are saved." ],
                                  [ "alert", "Sample alert: something went wrong." ] ])
    end

    it "shows the confirmed notice for demo=confirmed" do
      get admin_styleguide_path(demo: "confirmed")

      expect(live_toasts).to eq([ [ "status", "Action confirmed." ] ])
    end

    it "ignores any other demo value" do
      get admin_styleguide_path(demo: "anything")

      expect(live_toasts).to be_empty
    end
  end

  it "renders one confirmation dialog for data-turbo-confirm" do
    get admin_styleguide_path

    dialog = html.at("dialog#confirm-dialog[data-controller=confirm]")
    expect(dialog["role"]).to eq("alertdialog")
    expect(html.at("##{dialog["aria-labelledby"]}").text).to eq("Are you sure?")
    expect(html.css("dialog#confirm-dialog").size).to eq(1)
  end

  describe "PATCH" do
    let(:valid) { { name: "Aroha", email: "aroha@example.co.nz", password: "", plan: "growth", notes: "", terms: "1", updates: "0" } }

    it "re-renders invalid input with 422, the error summary and inline errors" do
      patch admin_styleguide_path, params: { sample: valid.merge(name: "", email: "nope", plan: "", terms: "0") }

      expect(response).to have_http_status(:unprocessable_content)
      summary = html.at("[role=alert][autofocus]")
      expect(summary.css("li a").map { |a| a["href"] }).to eq(%w[ #sample_name #sample_email #sample_plan #sample_terms ])
      expect(html.at("#sample_email")["aria-invalid"]).to eq("true")
      expect(html.at("#sample_email_error").text).to eq("Email is invalid")
      expect(html.at("#sample_email")["value"]).to eq("nope")
    end

    it "redirects valid input with a notice" do
      patch admin_styleguide_path, params: { sample: valid }

      expect(response).to redirect_to(admin_styleguide_path(anchor: "forms"))
      expect(response).to have_http_status(:see_other)
      follow_redirect!
      expect(response.body).to include("Sample form is valid.")
    end

    it "ignores attributes outside the permitted list" do
      patch admin_styleguide_path, params: { sample: valid.merge(admin: "1") }

      expect(response).to have_http_status(:see_other)
    end
  end
  end
end
