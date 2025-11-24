# This file is loaded by RSpec when running e2e tests.
# It does not load the full Rails environment, avoiding database cleaner and other hooks
# that are not needed for E2E tests.

require 'spec_helper'
require 'securerandom'

RSpec.configure do |config|
  config.before(:suite) do
    sleep 5
  end
end
