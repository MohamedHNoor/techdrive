# Illustrative scenarios for the homepage hero demo: everyday problems the
# agency's services address, each row shown as the problem and once solved.
# Example data only; it describes no real client, result or metric.
module HomepageDemoHelper
  # Each row: label, then [meta, status, tone] for the problem and solved views.
  # Each stat: label, problem value, solved value.
  DEMO_SCENARIOS = [
    {
      key: "enquiries", label: "Enquiries", service: "Business websites", service_slug: "business-websites",
      title: "New enquiries", path: "/admin/enquiries",
      rows: [
        [ "Kitchen renovation quote", [ "Contact form · 4 days ago", "No reply", "error" ], [ "Contact form · assigned to Sam", "Quote sent", "success" ] ],
        [ "Wholesale order question", [ "Email · 2 days ago", "Forwarded twice", "warning" ], [ "Email · assigned to Priya", "Replied", "success" ] ],
        [ "Booking for 12 March", [ "Phone message · yesterday", "Not logged", "warning" ], [ "Phone · logged by reception", "Booked", "success" ] ],
        [ "Question about delivery", [ "Contact form · 6 days ago", "Lost in inbox", "error" ], [ "Contact form · assigned to Sam", "In progress", "info" ] ]
      ],
      stats: [ [ "Waiting for a reply", "9", "1" ], [ "Oldest enquiry", "6 days", "Today" ], [ "Places to check", "3", "1" ] ],
      problem: "Enquiries arrive by form, email and phone, so some wait days for an answer and some are never seen.",
      solved: "A clear website and one enquiry list give every request an owner and a status, so nothing waits unseen."
    },
    {
      key: "jobs", label: "Job admin", service: "Custom software", service_slug: "custom-web-applications",
      title: "This week's jobs", path: "/jobs",
      rows: [
        [ "#1042 Section clearance", [ "Spreadsheet, invoice and CRM", "Typed 3 times", "warning" ], [ "Entered once · shared everywhere", "Synced", "success" ] ],
        [ "#1043 Fence repair", [ "Invoice total differs from quote", "Mismatch", "error" ], [ "Invoice built from the approved quote", "Invoiced", "success" ] ],
        [ "#1044 Garden design", [ "Waiting on a paper job sheet", "Not invoiced", "warning" ], [ "Job sheet completed on site", "Scheduled", "info" ] ],
        [ "#1045 Hedge trim", [ "Notes left in an email thread", "Missing details", "error" ], [ "Notes kept on the job", "Complete", "success" ] ]
      ],
      stats: [ [ "Times each job is typed", "3", "1" ], [ "Jobs not invoiced", "5", "0" ], [ "Totals that disagree", "2", "0" ] ],
      problem: "The same job is re-entered in several tools, so details drift apart and invoices go out late or wrong.",
      solved: "Custom software and integrations keep the schedule, invoice and customer record in step from one entry."
    },
    {
      key: "clients", label: "Client updates", service: "Client portals", service_slug: "client-portals-and-dashboards",
      title: "Client projects", path: "/projects",
      rows: [
        [ "Office fit-out", [ "Last update emailed 9 days ago", "Client chasing", "error" ], [ "Progress visible to the client", "On track", "success" ] ],
        [ "Brand refresh", [ "Files spread across 3 email threads", "Version unclear", "warning" ], [ "Latest files in one place", "v3 approved", "success" ] ],
        [ "Annual report", [ "Approval given over the phone", "No record", "error" ], [ "Approved in the portal", "Approved", "success" ] ],
        [ "Website launch", [ "Status kept in a private spreadsheet", "Not shared", "warning" ], [ "Shared timeline and checklist", "Live", "info" ] ]
      ],
      stats: [ [ "“Any update?” emails", "14", "2" ], [ "Files sent by email", "23", "0" ], [ "Approvals recorded", "1 of 4", "4 of 4" ] ],
      problem: "Clients cannot see progress, so they chase by email and approvals are hard to find later.",
      solved: "A secure client portal shows status, files and approvals, so clients check progress without chasing."
    }
  ].freeze

  def homepage_demo_scenarios = DEMO_SCENARIOS
end
