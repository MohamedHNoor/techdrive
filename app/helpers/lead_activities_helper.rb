module LeadActivitiesHelper
  # One entry on a lead's activity timeline, as components/timeline takes it
  # (docs/design-system.md §7). Kinds that later features add show their
  # humanized kind until they get their own title.
  def lead_activity_timeline_item(activity)
    icon, title = case activity.kind
    when "note" then [ "chat", "Note" ]
    when "stage_change"
      [ "arrow-right", "Moved from #{activity.metadata["from"].to_s.humanize} to #{activity.metadata["to"].to_s.humanize}" ]
    else
      [ "info", { "archived" => "Archived", "restored" => "Restored" }.fetch(activity.metadata["event"], activity.kind.humanize) ]
    end

    { icon: icon, title: title, meta: activity.actor&.name || "System", time: activity.occurred_at, body: activity.body }
  end
end
