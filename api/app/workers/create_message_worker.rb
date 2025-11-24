class CreateMessageWorker
  include Sidekiq::Worker

  sidekiq_options queue: :default, retry: 5

  sidekiq_retry_in do |count|
    10 * (count + 1) # (i.e. 10, 20, 30, 40, 50)
  end

  def perform(chat_id, message_number, body)
    if Message.exists?(chat_id: chat_id, number: message_number)
      logger.info "Message ##{message_number} already exists for chat #{chat_id}. Skipping."
      return
    end

    message = Message.new(chat_id: chat_id, number: message_number, body: body)
    if message.save
      ChatCountsSyncWorker.perform_async(chat_id)
    else
      logger.error "CreateMessageWorker: Failed to save message ##{message_number} for chat #{chat_id}. Errors: #{message.errors.full_messages.join(', ')}"
      raise 'Failed to save message'
    end
  rescue ActiveRecord::RecordNotUnique
    logger.warn "CreateMessageWorker: Message ##{message_number} for chat #{chat_id} already exists (RecordNotUnique)."
  end
end
