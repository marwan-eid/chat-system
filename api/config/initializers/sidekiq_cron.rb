# This configuration schedules periodic jobs for Sidekiq
# It ensures that the counter caches are regularly synchronized.


schedule = {
  'Sync All Application Chat Counts' => {
    'class' => 'ApplicationsCountsSyncSchedulerWorker',
    'cron'  => '15 * * * *', # Every hour at 15 minutes past the hour
    'queue' => 'low'
  },
  'Sync All Chat Message Counts' => {
    'class' => 'ChatsCountsSyncSchedulerWorker',
    'cron'  => '45 * * * *', # Every hour at 45 minutes past the hour
    'queue' => 'low'
  }
}

# Load the schedule into Sidekiq-Cron
# The check `Sidekiq.server?` ensures this only runs on the Sidekiq server process
# and not on the Rails console or web server.
if Sidekiq.server?
  Sidekiq::Cron::Job.load_from_hash!(schedule)
end
