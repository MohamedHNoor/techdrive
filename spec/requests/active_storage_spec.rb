require "rails_helper"

RSpec.describe "Active Storage and Action Text setup", type: :request do
  let(:direct_upload_params) do
    { blob: { filename: "photo.png", byte_size: 10, checksum: Digest::MD5.base64digest("x" * 10), content_type: "image/png" } }
  end

  it "keys every storage and rich text table by uuid" do
    connection = ActiveRecord::Base.connection

    %w[ active_storage_blobs active_storage_attachments active_storage_variant_records action_text_rich_texts ].each do |table|
      expect(connection.columns(table).find { it.name == "id" }.sql_type).to eq("uuid"), table
    end
    expect(connection.columns("active_storage_attachments").find { it.name == "record_id" }.sql_type).to eq("uuid")
    expect(connection.columns("active_storage_attachments").find { it.name == "blob_id" }.sql_type).to eq("uuid")
    expect(connection.columns("action_text_rich_texts").find { it.name == "record_id" }.sql_type).to eq("uuid")
  end

  it "offers a public service for site images" do
    expect(ActiveStorage::Blob.services.fetch(:local_public).public?).to be(true)
    expect(ActiveStorage::Blob.services.fetch(:local).public?).to be(false)
  end

  describe "direct uploads" do
    it "are closed to signed-out visitors" do
      expect { post rails_direct_uploads_path, params: direct_upload_params, as: :json }
        .not_to change(ActiveStorage::Blob, :count)
      expect(response).to have_http_status(:not_found)
    end

    it "are closed to a signed-in administrator" do
      sign_in_as(world.admin)

      expect { post rails_direct_uploads_path, params: direct_upload_params, as: :json }
        .not_to change(ActiveStorage::Blob, :count)
      expect(response).to have_http_status(:not_found)
    end
  end

  # The import map may name trix; only the rich-text controller imports it.
  it "does not load or preload the rich text editor on public pages" do
    get root_path
    html = Nokogiri::HTML(response.body)

    expect(html.css("link[rel=modulepreload]").map { it["href"] }).not_to include(a_string_matching(/trix|actiontext/))
    expect(html.css("script:not([type=importmap])").map(&:text).join).not_to match(/trix|actiontext/)
  end
end
