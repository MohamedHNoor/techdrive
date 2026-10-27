# Move one ordered CMS record up or down within its group (Positionable).
module MovesContent
  extend ActiveSupport::Concern

  DIRECTIONS = { "up" => :move_higher!, "down" => :move_lower! }.freeze

  def update
    move = DIRECTIONS[params[:direction]] or return head(:unprocessable_content)

    content_record.public_send(move)
    redirect_to content_return_path, status: :see_other
  end
end
