require "rails_helper"

RSpec.describe "Admin navigation links", type: :request do
  def html = Nokogiri::HTML(response.body)

  describe "a content manager" do
    before { sign_in_as(world.staff_content) }

    it "adds, edits and deletes links" do
      get admin_navigation_links_path
      expect(html.text).to include("No header links yet.", "No footer links yet.")

      get new_admin_navigation_link_path(location: "footer")
      expect(html.at("#navigation_link_location option[selected]")["value"]).to eq("footer")

      expect { post admin_navigation_links_path, params: { navigation_link: { location: "header", label: "Services", url: "/services", new_tab: "0" } } }
        .to change(NavigationLink, :count).by(1)
      expect(response).to redirect_to(admin_navigation_links_path(anchor: "header"))
      link = NavigationLink.last
      expect(link).to have_attributes(label: "Services", status: "draft", position: 1)

      patch admin_navigation_link_path(link), params: { navigation_link: { label: "GitHub", url: "https://github.com/nodeva", new_tab: "1" } }
      expect(link.reload).to have_attributes(label: "GitHub", new_tab: true)

      get admin_navigation_links_path
      item = html.at("ol[aria-label='Header links in order'] li")
      expect(item.text).to include("GitHub", "https://github.com/nodeva", "New tab", "Draft")

      expect { delete admin_navigation_link_path(link) }.to change(NavigationLink, :count).by(-1)
      expect(flash[:notice]).to eq("Link deleted.")
    end

    it "puts a link moved to the other location last there" do
      create(:navigation_link, location: "footer")
      link = create(:navigation_link)

      patch admin_navigation_link_path(link), params: { navigation_link: { location: "footer" } }
      expect(link.reload).to have_attributes(location: "footer", position: 2)
    end

    it "shows errors for an unsafe link" do
      post admin_navigation_links_path, params: { navigation_link: { location: "header", label: "", url: "javascript:alert(1)" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(html.at("[role=alert]").text).to include("Label can't be blank", "Url must be a path like /services or an https:// address")
      expect(NavigationLink.count).to eq(0)
    end

    it "escapes labels and URLs" do
      create(:navigation_link, label: "<script>x</script>", url: "/a?b=<i>")
      get admin_navigation_links_path

      expect(response.body).not_to include("<script>x</script>", "<i>")
    end

    it "gives 404 for an unknown link" do
      get edit_admin_navigation_link_path(SecureRandom.uuid)
      expect(response).to have_http_status(:not_found)
    end
  end

  it "refuses staff without the content permission" do
    link = create(:navigation_link)
    sign_in_as(world.staff_sam)

    get admin_navigation_links_path
    expect(response).to have_http_status(:forbidden)
    post admin_navigation_links_path, params: { navigation_link: { location: "header", label: "x", url: "/x" } }
    expect(response).to have_http_status(:forbidden)
    patch admin_navigation_link_path(link), params: { navigation_link: { label: "Hacked" } }
    expect(response).to have_http_status(:forbidden)
    delete admin_navigation_link_path(link)
    expect(response).to have_http_status(:forbidden)
    expect(link.reload.label).not_to eq("Hacked")
  end
end
