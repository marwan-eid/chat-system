require 'rails_helper'
require 'sidekiq/testing'
Sidekiq::Testing.fake!

RSpec.describe CreateChatWorker, type: :worker do
  let(:application) { FactoryBot.create(:application) }

  it 'creates a new chat and enqueues a sync worker' do
    expect do
      CreateChatWorker.perform_async(application.id, 1)
    end.to change(CreateChatWorker.jobs, :size).by(1)

    expect do
      CreateChatWorker.drain
    end.to change(Chat, :count).by(1)

    expect(AppCountsSyncWorker.jobs.size).to eq(1)
  end
end
