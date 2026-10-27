# Display order for CMS records: `positionable scope: :page_id` (scope optional).
# New records, and records moved to another scope, go last in their scope;
# moves swap with the neighbour. Equal
# positions can only arise from concurrent writes and sort by creation time.
module Positionable
  extend ActiveSupport::Concern

  included do
    scope :ordered, -> { order(:position, :created_at) }

    before_validation :append_position, if: -> { position.blank? || moved_to_another_scope? }
  end

  class_methods do
    def positionable(scope: nil)
      @position_scope = scope
    end

    def position_scope = @position_scope
  end

  def move_higher! = swap_with(siblings.where(position: ...position).reorder(position: :desc, created_at: :desc).first)
  def move_lower! = swap_with(siblings.where(position: (position + 1)..).ordered.first)

  private
    def siblings
      relation = self.class.where.not(id: id)
      column = self.class.position_scope
      column ? relation.where(column => public_send(column)) : relation
    end

    def moved_to_another_scope?
      column = self.class.position_scope
      persisted? && column.present? && will_save_change_to_attribute?(column)
    end

    def append_position
      relation = self.class.all
      column = self.class.position_scope
      relation = relation.where(column => public_send(column)) if column
      self.position = relation.maximum(:position).to_i + 1
    end

    def swap_with(neighbour)
      return false unless neighbour

      transaction do
        mine, theirs = position, neighbour.position
        update!(position: theirs)
        neighbour.update!(position: mine)
      end
      true
    end
end
