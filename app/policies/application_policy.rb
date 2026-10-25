# Default deny (ADR-011): every action is refused and every scope is empty
# until a policy opens exactly what it needs (docs/authorization.md §1).
class ApplicationPolicy
  attr_reader :user, :record

  def initialize(user, record)
    @user = user
    @record = record
  end

  def index? = false
  def show? = false
  def create? = false
  def new? = create?
  def update? = false
  def edit? = update?
  def destroy? = false

  class Scope
    def initialize(user, scope)
      @user = user
      @scope = scope
    end

    def resolve = scope.none

    private
      attr_reader :user, :scope
  end
end
