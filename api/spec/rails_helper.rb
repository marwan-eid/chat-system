ENV['RAILS_ENV'] = 'test'
require 'spec_helper'
require_relative '../config/environment'
abort("The Rails environment is running in production mode!") if Rails.env.production?
require 'rspec/rails'
require 'factory_bot_rails'
require 'database_cleaner'
require 'sidekiq/testing'
require 'elasticsearch/rails' # Add this line

module JsonHelpers
  def json
    JSON.parse(response.body())
  end
end

begin
  
end

RSpec.configure do |config|
  config.fixture_paths = ["#{::Rails.root}/spec/fixtures"]
  config.use_transactional_fixtures = false # Disable transactional fixtures when using database_cleaner truncation
  config.infer_spec_type_from_file_location!
  # config.filter_rails_from_backtrace!

  config.include JsonHelpers, type: :request
  config.include FactoryBot::Syntax::Methods

  config.before(:suite) do
    # Recreate Elasticsearch index
    Message.__elasticsearch__.create_index! unless Message.__elasticsearch__.index_exists?
    
    # Clean database
    DatabaseCleaner.clean_with(:truncation)
  end

  config.before(:each) do
    DatabaseCleaner.strategy = :transaction
  end

  config.before(:each, type: :request) do
    DatabaseCleaner.strategy = :truncation
  end

  config.before(:each) do
    # Cleans out the Elasticsearch index
    Message.__elasticsearch__.delete_index! if Message.__elasticsearch__.index_exists?
    Message.__elasticsearch__.create_index!
  end

  config.around(:each) do |example|
    DatabaseCleaner.cleaning do
      example.run
    end
  end

  # Sidekiq testing configuration
  config.before(:each) do
    Sidekiq::Worker.clear_all
  end
  Sidekiq::Testing.fake!
end
