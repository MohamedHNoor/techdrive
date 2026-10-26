module StaffMembersHelper
  # Label and hint for each staff flag (docs/authorization.md §2.1), in User::STAFF_FLAGS order.
  STAFF_PERMISSIONS = {
    manage_leads: [ "Manage leads", "See and edit all leads, assign leads and create proposals." ],
    manage_content: [ "Manage content", "Edit website pages, services, portfolio, testimonials, FAQs, navigation and media." ],
    view_finance: [ "View finance", "Read invoices, payments, receipts and financial reports." ],
    manage_finance: [ "Manage finance", "Create and issue invoices, record bank transfers, issue credit notes and refunds. Needs View finance." ],
    access_support: [ "Support access", "See every client organisation, project and conversation, read-only. Takes effect with client conversations." ],
    manage_projects: [ "Manage projects", "Create projects, assign staff and change billing terms. Takes effect with projects." ],
    approve_time: [ "Approve time", "Approve logged hours before they are invoiced. Takes effect with time tracking." ],
    view_reports: [ "View reports", "See workload and project reports, without money figures. Takes effect with reports." ]
  }.freeze

  def staff_permission_label(flag) = STAFF_PERMISSIONS.fetch(flag.to_sym).first

  def granted_staff_permissions(membership)
    User::STAFF_FLAGS.select { membership.public_send(:"can_#{it}?") }.map { staff_permission_label(it) }
  end
end
