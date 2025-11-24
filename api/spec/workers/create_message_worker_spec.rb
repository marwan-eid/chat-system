require 'rails_helper'
require 'sidekiq/testing'
Sidekiq::Testing.fake!

RSpec.describe CreateMessageWorker, type: :worker do
  let(:application) { FactoryBot.create(:application) }
  let(:chat) { FactoryBot.create(:chat, application: application) }

  it 'creates a new message and enqueues a sync worker' do
    expect do
      CreateMessageWorker.perform_async(chat.id, 1, 'Test Message')
    end.to change(CreateMessageWorker.jobs, :size).by(1)

    expect do
      CreateMessageWorker.drain
    end.to change(Message, :count).by(1)

    expect(ChatCountsSyncWorker.jobs.size).to eq(1)
  end
end
