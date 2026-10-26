# Lookups compare the already-lowercased email_address directly, which the unique
# lower(email_address) index cannot serve (F-06). That index still enforces uniqueness.
class AddEmailAddressIndexToUsers < ActiveRecord::Migration[8.1]
  def change
    add_index :users, :email_address
  end
end
