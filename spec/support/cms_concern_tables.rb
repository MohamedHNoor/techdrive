# Test-only tables for the shared CMS concerns, which no real model uses until
# feature 11. Created once per spec file that needs them and dropped after.
module CmsConcernTables
  def self.create!
    connection = ActiveRecord::Base.connection
    connection.create_table :cms_test_records, id: :uuid, force: true do |t|
      t.string :title
      t.string :slug, null: false
      t.string :status, null: false, default: "draft"
      t.datetime :published_at
      t.uuid :group_id
      t.integer :position, null: false
      t.timestamps
    end
    connection.add_index :cms_test_records, :slug, unique: true
    connection.create_table :cms_test_drafts, id: :uuid, force: true do |t|
      t.string :status, null: false, default: "draft"
      t.timestamps
    end
    [ CmsTestRecord, CmsTestDraft ].each(&:reset_column_information)
  end

  def self.drop!
    connection = ActiveRecord::Base.connection
    connection.drop_table :cms_test_records, if_exists: true
    connection.drop_table :cms_test_drafts, if_exists: true
  end
end

class CmsTestRecord < ApplicationRecord
  include Publishable, Sluggable, Positionable, CmsRichText

  sluggable from: :title
  positionable scope: :group_id
  cms_rich_text :body
end

# Publishable without a published_at column, and a required rich text field.
class CmsTestDraft < ApplicationRecord
  include Publishable, CmsRichText

  cms_rich_text :answer, required: true
end
