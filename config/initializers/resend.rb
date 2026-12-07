# Production delivers mail through Resend (ADR-018). Development and test never
# call it, so the key is unset there.
Resend.api_key = ENV["RESEND_API_KEY"].presence
