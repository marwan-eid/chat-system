require 'rails_helper'

RSpec.describe ChatCountsSyncWorker, type: :worker do
  it 'updates the messages_count of a chat' do
    # 1. Setup: Create a chat and some messages for it.
    # The chat factory creates it with messages_count: 0 by default.
    chat = FactoryBot.create(:chat)
    FactoryBot.create_list(:message, 5, chat: chat)

    # 2. Verify initial state: The count is still the default value.
    expect(chat.messages_count).to eq(0)

    # 3. Action: Invoke the worker directly.
    described_class.new.perform(chat.id)

    # 4. Assert the result: Reload the chat from the database
    # and check if the count has been updated.
    expect(chat.reload.messages_count).to eq(5)
  end
end
