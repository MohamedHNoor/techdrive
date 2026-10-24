# UUID primary keys for every generated table (ADR-003). PostgreSQL's built-in
# gen_random_uuid() supplies the default, so no extension is needed.
Rails.application.config.generators do |g|
  g.orm :active_record, primary_key_type: :uuid
end
