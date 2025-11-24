class AppCountsSyncWorker
  include Sidekiq::Worker

  sidekiq_options queue: :low

  def perform(application_id)
    app = Application.find(application_id)
    Application.where(id: app.id).update_all(chats_count: app.chats.count)
  end
end
