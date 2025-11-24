class ChatsCountsSyncSchedulerWorker
  include Sidekiq::Worker

  sidekiq_options queue: :low

  def perform
    Chat.find_in_batches do |chats|
      chats.each do |chat|
        ChatCountsSyncWorker.perform_async(chat.id)
      end
    end
  end
end
