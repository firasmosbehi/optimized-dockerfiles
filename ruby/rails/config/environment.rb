require_relative 'application'

# Fail at boot, not on the first request
if Rails.env.production? && ENV['SECRET_KEY_BASE'].to_s.empty?
  abort 'SECRET_KEY_BASE is not set'
end

Rails.application.initialize!
