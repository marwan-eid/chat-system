require 'rails_helper'

RSpec.describe AppCountsSyncWorker, type: :worker do
  it 'updates the chats_count of an application' do
    # 1. Setup: Create an application and some chats for it.
    # The application factory creates it with chats_count: 0 by default.
    application = FactoryBot.create(:application)
    FactoryBot.create_list(:chat, 3, application: application)

    # 2. Verify initial state: The count is still the default value.
    expect(application.chats_count).to eq(0)

    # 3. Action: Invoke the worker directly, just like Sidekiq would.
    described_class.new.perform(application.id)

    # 4. Assert the result: Reload the application from the database
    # and check if the count has been updated.
    expect(application.reload.chats_count).to eq(3)
  end
end
