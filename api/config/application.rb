require_relative "boot"

require "rails"
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "action_controller/railtie"
require "action_view/railtie"
require "pagy"

Bundler.require(*Rails.groups)

module ChatSystem
  class Application < Rails::Application
    config.load_defaults 7.1
    config.api_only = true

    # Enable session middleware for Sidekiq Web UI
    config.middleware.use ActionDispatch::Cookies
    config.middleware.use ActionDispatch::Session::CookieStore, key: '_sidekiq_session'

    config.time_zone = "UTC"
    config.hosts << "api:3000"
    config.hosts << "www.example.com"
  end
end
