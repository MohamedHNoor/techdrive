require "io/console"

namespace :techdrive do
  desc "Create the first administrator (prompts for name, email and password)"
  task create_admin: :environment do
    prompt = ->(label) { print "#{label}: "; $stdin.gets.to_s.strip }
    # Hides typing on a terminal; piped input is read as-is.
    secret = ->(label) do
      print "#{label}: "
      ($stdin.tty? ? $stdin.noecho(&:gets).tap { puts } : $stdin.gets).to_s.chomp
    end

    result = Staff::CreateFirstAdmin.call(
      name: prompt.("Name"),
      email_address: prompt.("Email address"),
      password: secret.("Password (at least #{User::MINIMUM_PASSWORD_LENGTH} characters)"),
      password_confirmation: secret.("Repeat password")
    )

    if result.success?
      puts "Administrator #{result.record.email_address} created."
    else
      result.errors.each { |error| warn error }
      exit 1
    end
  end
end
