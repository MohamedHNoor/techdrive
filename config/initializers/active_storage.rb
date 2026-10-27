# Nothing in the app uses direct uploads (the media library posts the file with
# its form), so the endpoint Active Storage opens to everyone answers 404.
Rails.application.config.to_prepare do
  ActiveStorage::DirectUploadsController.before_action { head :not_found }
end
