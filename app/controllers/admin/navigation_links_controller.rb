# Public header links, managed by content managers.
class Admin::NavigationLinksController < Admin::BaseController
  include ManagesContent

  before_action :set_navigation_link, only: %i[ edit update destroy ]

  def index
    @navigation_links = header_links.ordered
  end

  def new
    @navigation_link = NavigationLink.new(location: "header")
  end

  def create
    @navigation_link = NavigationLink.new(navigation_link_params.merge(location: "header"))

    if @navigation_link.save
      redirect_to admin_navigation_links_path, notice: "Link added."
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit
  end

  def update
    if @navigation_link.update(navigation_link_params)
      redirect_to admin_navigation_links_path, notice: "Link saved."
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    @navigation_link.destroy!
    redirect_to admin_navigation_links_path, notice: "Link deleted.", status: :see_other
  end

  private
    def content_model = NavigationLink

    def header_links = content_scope.where(location: "header")

    def set_navigation_link
      @navigation_link = header_links.find(params[:id])
    end

    def navigation_link_params
      params.expect(navigation_link: %i[ label url new_tab ])
    end
end
