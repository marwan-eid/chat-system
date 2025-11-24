class CreateChatWorker
  include Sidekiq::Worker

  sidekiq_options queue: :default

  def perform(application_id, number)
    Chat.create!(application_id: application_id, number: number, messages_count: 0)
    AppCountsSyncWorker.perform_async(application_id)
  rescue ActiveRecord::RecordNotUnique
    # rare duplicate due to network retry; ignore
  end
end
