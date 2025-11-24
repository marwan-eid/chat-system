namespace :counts do
  desc 'Sync chats_count for all applications and messages_count for all chats'
  task sync: :environment do
    Application.find_each { |app| AppCountsSyncWorker.perform_async(app.id) }
    Chat.find_each { |chat| ChatCountsSyncWorker.perform_async(chat.id) }
  end
end
