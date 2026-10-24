class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class

  # UUIDs have no order, so `first` and `last` sort by creation time instead.
  self.implicit_order_column = :created_at
end
