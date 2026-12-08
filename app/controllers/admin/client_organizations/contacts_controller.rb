# The overview's Contacts tab (docs/authorization.md §3.1): the organisation's
# memberships, inviting a contact, and changing a contact's role and flags.
class Admin::ClientOrganizations::ContactsController < Admin::BaseController
  ACCESS_ATTRIBUTES = %w[ role billing_contact approver ].freeze
  INVITE_ATTRIBUTES = [ :name, :email_address, *ACCESS_ATTRIBUTES.map(&:to_sym) ].freeze

  # Checked before any lookup, so refused staff always get 403, never 404.
  before_action(only: :index) { authorize [ :admin, ClientOrganization ], :show? }
  before_action(except: :index) { authorize [ :admin, ClientOrganization ], :update? }
  before_action :set_organization
  before_action :set_membership, only: %i[ edit update ]

  def index
    @memberships = @organization.organization_memberships.joins(:user).preload(:user)
      .order(Arel.sql("organization_memberships.role = 'owner' DESC")).merge(User.order(:name)).order(:id)
  end

  def new
    authorize [ :admin, OrganizationMembership ]
    @invite = Clients::Invite.new
  end

  def create
    authorize [ :admin, OrganizationMembership ]
    @invite = Clients::Invite.new(params.expect(contact: INVITE_ATTRIBUTES))

    if @invite.save(organization: @organization, invited_by: Current.user)
      redirect_to admin_client_organization_contacts_path(@organization), notice: invite_notice
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit
    authorize [ :admin, @membership ]
  end

  # Only the role and flags change here; name, email and account belong to the user.
  def update
    authorize [ :admin, @membership ]
    @membership.assign_attributes(params.expect(contact: ACCESS_ATTRIBUTES.map(&:to_sym)))

    if save_with_audit
      redirect_to admin_client_organization_contacts_path(@organization), notice: "Saved #{@membership.user.name}.",
        status: :see_other
    else
      render :edit, status: :unprocessable_content
    end
  end

  private
    def set_organization
      @organization = policy_scope([ :admin, ClientOrganization ]).find(params[:client_organization_id])
    end

    # Through the organisation, so another organisation's contact is a 404.
    def set_membership
      @membership = @organization.organization_memberships.includes(:user).find(params[:id])
    end

    # Changes are read after saving, so an owner's stored flags are recorded as saved.
    def save_with_audit
      OrganizationMembership.transaction do
        next false unless @membership.save

        changes = @membership.saved_changes.slice(*ACCESS_ATTRIBUTES)
        if changes.any?
          AuditLog.record!(action: "organization_membership.changed", actor: Current.user, auditable: @membership,
            client_organization: @organization, metadata: { change: "updated", changes: changes })
        end
        true
      end
    end

    def invite_notice
      user = @invite.membership.user
      if @invite.invitation_link_sent?
        "Invitation sent to #{user.email_address}."
      else
        "Added #{user.name}. They've been emailed that they can now see #{@organization.name}."
      end
    end
end
