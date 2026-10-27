require "rails_helper"

RSpec.describe "Admin content publishing and ordering", type: :request do
  let(:page) { create(:page) }
  let(:section) { create(:page_section, page:) }
  let(:link) { create(:navigation_link) }
  let(:service) { create(:service) }

  def publish_path_for(record)
    case record
    when Page then admin_page_publication_path(record)
    when PageSection then admin_page_section_publication_path(record.page, record)
    when NavigationLink then admin_navigation_link_publication_path(record)
    when Service then admin_service_publication_path(record)
    end
  end

  { "page" => :page, "section" => :section, "navigation link" => :link, "service" => :service }.each do |name, record_name|
    describe "a #{name}" do
      let(:record) { public_send(record_name) }

      it "is published and moved to drafts with one audit row each" do
        sign_in_as(world.staff_content)

        expect { post publish_path_for(record) }.to change(AuditLog, :count).by(1)
        expect(record.reload).to be_published
        expect(record.published_at).to be_present if record.has_attribute?(:published_at)
        expect(flash[:notice]).to eq("Published.")
        expect(AuditLog.last).to have_attributes(action: "content.published", actor: world.staff_content, auditable: record,
                                                 metadata: { "type" => record.class.name })

        expect { post publish_path_for(record) }.not_to change(AuditLog, :count)

        expect { delete publish_path_for(record) }.to change(AuditLog, :count).by(1)
        expect(record.reload).to be_draft
        expect(flash[:notice]).to eq("Moved to drafts.")
        expect(AuditLog.last.action).to eq("content.unpublished")

        expect { delete publish_path_for(record) }.not_to change(AuditLog, :count)
      end

      it "can't be published by staff without the content permission" do
        record
        sign_in_as(world.staff_sam)

        expect { post publish_path_for(record) }.not_to change(AuditLog, :count)
        expect(response).to have_http_status(:forbidden)
        expect(record.reload).to be_draft
      end
    end
  end

  it "gives 404 for a section addressed through another page" do
    sign_in_as(world.admin)
    other_page = create(:page)

    post admin_page_section_publication_path(other_page, section)
    expect(response).to have_http_status(:not_found)
    patch admin_page_section_position_path(other_page, section), params: { direction: "up" }
    expect(response).to have_http_status(:not_found)
    expect(section.reload).to be_draft
  end

  describe "positions" do
    before { sign_in_as(world.admin) }

    it "moves sections within their page" do
      first = create(:page_section, page:)
      second = create(:page_section, page:)

      patch admin_page_section_position_path(page, second), params: { direction: "up" }

      expect(response).to redirect_to(edit_admin_page_path(page, anchor: "sections"))
      expect(page.page_sections.reload).to eq([ second, first ])
    end

    it "moves links within their location only" do
      header_one = create(:navigation_link)
      header_two = create(:navigation_link)
      footer = create(:navigation_link, location: "footer")

      patch admin_navigation_link_position_path(header_one), params: { direction: "down" }
      expect(NavigationLink.where(location: "header").ordered).to eq([ header_two, header_one ])

      patch admin_navigation_link_position_path(footer), params: { direction: "up" }
      expect(footer.reload.position).to eq(1)
    end

    it "refuses an unknown direction" do
      record = section

      patch admin_page_section_position_path(page, record), params: { direction: "sideways" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(record.reload.position).to eq(1)
    end

    it "is refused to staff without the content permission" do
      record = link
      sign_in_as(world.staff_sam)

      patch admin_navigation_link_position_path(record), params: { direction: "down" }
      expect(response).to have_http_status(:forbidden)
    end
  end
end
