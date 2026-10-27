# Public header and footer links, managed by content managers.
class Admin::NavigationLinksController < Admin::BaseController
  include ManagesContent

  before_action :set_navigation_link, only: %i[ edit update destroy ]

  def index
    @navigation_links = content_scope.ordered.group_by(&:location)
  end

  def new
    @navigation_link = NavigationLink.new(location: NavigationLink::LOCATIONS.include?(params[:location]) ? params[:location] : "header")
  end

  def create
    @navigation_link = NavigationLink.new(navigation_link_params)

    if @navigation_link.save
      redirect_to admin_navigation_links_path(anchor: @navigation_link.location), notice: "Link added."
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit
  end

  # Moving a link to the other location puts it last there (Positionable).
  def update
    if @navigation_link.update(navigation_link_params)
      redirect_to admin_navigation_links_path(anchor: @navigation_link.location), notice: "Link saved."
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    @navigation_link.destroy!
    redirect_to admin_navigation_links_path(anchor: @navigation_link.location), notice: "Link deleted.", status: :see_other
  end

  private
    def content_model = NavigationLink

    def set_navigation_link
      @navigation_link = content_scope.find(params[:id])
    end

    def navigation_link_params
      params.expect(navigation_link: %i[ location label url new_tab ])
    end
end
