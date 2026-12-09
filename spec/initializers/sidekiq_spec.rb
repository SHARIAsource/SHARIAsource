require 'rails_helper'

describe 'config/initializers/sidekiq.rb' do
  let(:heartbeat) { Rails.root.join('tmp', 'sidekiq-heartbeat-spec').to_s }

  around do |example|
    logger = Rails.logger
    FileUtils.rm_f(heartbeat)
    example.run
  ensure
    Rails.logger = logger
    FileUtils.rm_f(heartbeat)
  end

  it 'configures the worker and touches the heartbeat file on startup' do
    allow(Sidekiq).to receive(:server?).and_return(true)
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with('SIDEKIQ_HEARTBEAT_FILE').and_return(heartbeat)
    config = Sidekiq.default_configuration
    threads = Thread.list

    load Rails.root.join('config', 'initializers', 'sidekiq.rb')
    config[:lifecycle_events][:startup].last.call
    Timeout.timeout(5) { sleep 0.1 until File.exist?(heartbeat) }

    expect(config[:average_scheduled_poll_interval]).to eq 15
    expect(Rails.logger).to eq config.logger
  ensure
    (Thread.list - threads).each(&:kill) if threads
  end
end
