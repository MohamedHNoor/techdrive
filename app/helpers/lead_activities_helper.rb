module LeadActivitiesHelper
  # One entry on a lead's activity timeline, as components/timeline takes it
  # (docs/design-system.md §7). Kinds that later features add show their
  # humanized kind until they get their own title.
  def lead_activity_timeline_item(activity)
    icon, title = case activity.kind
    when "note" then [ "chat", "Note" ]
    when "stage_change"
      [ "arrow-right", "Moved from #{activity.metadata["from"].to_s.humanize} to #{activity.metadata["to"].to_s.humanize}" ]
    when "assignment" then [ "users", assignment_title(activity.metadata) ]
    when "proposal" then [ "doc", "Issued proposal #{activity.metadata["number"]}" ]
    when "conversion" then [ "building", "Converted to #{activity.metadata["client_organization_name"]}" ]
    else
      [ "info", { "archived" => "Archived", "restored" => "Restored" }.fetch(activity.metadata["event"], activity.kind.humanize) ]
    end

    { icon: icon, title: title, meta: activity.actor&.name || "System", time: activity.occurred_at, body: activity.body }
  end

  private
    # The names were copied when the lead was assigned, so this needs no user lookups.
    def assignment_title(metadata)
      from, to = metadata.values_at("from_name", "to_name")
      if metadata["from_id"].nil? then "Assigned to #{to}"
      elsif metadata["to_id"].nil? then "Unassigned from #{from}"
      else "Reassigned from #{from} to #{to}"
      end
    end
end
