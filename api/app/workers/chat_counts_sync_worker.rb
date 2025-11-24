class ChatCountsSyncWorker
  include Sidekiq::Worker

  sidekiq_options queue: :low

  def perform(chat_id)
    chat = Chat.find(chat_id)
    Chat.where(id: chat.id).update_all(messages_count: chat.messages.count)
  end
end
