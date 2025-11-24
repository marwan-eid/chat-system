class ApplicationsCountsSyncSchedulerWorker
  include Sidekiq::Worker

  sidekiq_options queue: :low

  def perform
    Application.find_in_batches do |applications|
      applications.each do |app|
        AppCountsSyncWorker.perform_async(app.id)
      end
    end
  end
end
