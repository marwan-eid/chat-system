require 'rails_helper'
require 'sidekiq/cron/job'

RSpec.describe 'Sidekiq Cron Schedule' do
  before do
    # Ensure the server is not running to avoid loading the schedule twice
    allow(Sidekiq).to receive(:server?).and_return(true)
    # Load the initializer to populate the schedule
    load Rails.root.join('config/initializers/sidekiq_cron.rb')
  end

  it 'schedules the ApplicationsCountsSyncSchedulerWorker to run hourly' do
    job = Sidekiq::Cron::Job.find('Sync All Application Chat Counts')

    expect(job).not_to be_nil
    expect(job.klass.constantize.get_sidekiq_options['queue']).to eq(:low)
  end

  it 'schedules the ChatsCountsSyncSchedulerWorker to run hourly' do
    job = Sidekiq::Cron::Job.find('Sync All Chat Message Counts')

    expect(job).not_to be_nil
    expect(job.klass).to eq('ChatsCountsSyncSchedulerWorker')
    expect(job.cron).to eq('45 * * * *')
    expect(job.klass.constantize.get_sidekiq_options['queue']).to eq(:low)
  end
end
