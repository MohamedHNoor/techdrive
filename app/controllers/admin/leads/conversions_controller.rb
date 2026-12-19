# Converts a Won lead into a client (docs/authorization.md §3.1, Lead
# conversion; feature 23): a new or existing client organisation, with the
# lead's contact person added to it. Crm::LeadConversion does the work under
# the lead's lock; a lead that was converted or moved meanwhile is refused.
class Admin::Leads::ConversionsController < Admin::BaseController
  NOT_WON = "Only a Won lead can be converted.".freeze
  RESTORE_FIRST = "Restore this lead before converting it.".freeze
  FIELDS = %i[ organization_choice organization_name country client_organization_id contact_name contact_email role ].freeze

  # Checked before any lookup, so refused users always get 403, never 404.
  before_action { authorize [ :admin, Lead ], :convert? }
  before_action :set_lead
  before_action -> { refuse(@lead) }, unless: -> { @lead.convertible? }

  def new
    @conversion = Crm::LeadConversion.for(@lead)
    @organizations = ClientOrganization.current.name_order
  end

  def create
    @conversion = Crm::LeadConversion.new(@lead, params.expect(conversion: FIELDS))

    case @conversion.call(by: Current.user)
    when :converted
      redirect_to admin_client_organization_path(@conversion.organization), notice: converted_notice, status: :see_other
    when :invalid
      @organizations = ClientOrganization.current.name_order
      render :new, status: :unprocessable_content
    else
      # The service read the lead again under its lock, so this says why now.
      refuse(@lead)
    end
  end

  private
    def set_lead
      @lead = policy_scope([ :admin, Lead ]).find(params[:lead_id])
    end

    def refuse(lead)
      alert = if lead.converted? then "This lead was already converted to #{lead.client_organization.name}."
      elsif lead.archived? then RESTORE_FIRST
      else NOT_WON
      end
      redirect_to admin_lead_path(lead), alert:, status: :see_other
    end

    def converted_notice
      organization = @conversion.organization
      contact = @conversion.membership.user
      converted = "Converted #{@lead.contact_name} into #{organization.name}."
      if !@conversion.invited?
        "#{converted} #{contact.name} is already a contact."
      elsif @conversion.invite.invitation_link_sent?
        "#{converted} Invitation sent to #{contact.email_address}."
      else
        "#{converted} #{contact.name} has been emailed that they can now see #{organization.name}."
      end
    end
end
