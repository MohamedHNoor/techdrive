# Client organisation records (docs/authorization.md §3.1). Organisations are
# archived and restored by ClientOrganizations::ArchivesController, never deleted.
class Admin::ClientOrganizationsController < Admin::BaseController
  DETAIL_ATTRIBUTES = %i[ name country default_currency billing_email phone address_line1 address_line2 city region
                          postal_code tax_identifier notes ].freeze

  # Checked before any lookup, so refused staff always get 403, never 404.
  before_action { authorize [ :admin, ClientOrganization ] }
  before_action :set_organization, only: %i[ show edit update ]

  def index
    @archived = params[:status] == "archived"
    organizations = policy_scope([ :admin, ClientOrganization ])
    @organizations = (@archived ? organizations.archived : organizations.current).name_order.with_contacts_count.load
  end

  def show
  end

  def new
    @organization = ClientOrganization.new
  end

  def create
    @organization = ClientOrganization.new(params.expect(client_organization: DETAIL_ATTRIBUTES))

    if @organization.save
      redirect_to admin_client_organization_path(@organization), notice: "Added #{@organization.name}."
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit
  end

  # The status param can move between active and inactive only; the model refuses any change into or out of archived.
  def update
    if @organization.update(params.expect(client_organization: [ *DETAIL_ATTRIBUTES, :status ]))
      redirect_to admin_client_organization_path(@organization), notice: "Saved #{@organization.name}."
    else
      render :edit, status: :unprocessable_content
    end
  end

  private
    def set_organization
      @organization = policy_scope([ :admin, ClientOrganization ]).find(params[:id])
    end
end
