require 'rails_helper'

# see #152: a database that stops answering on an open connection. Here
# every query on the connection waits, which is what the app sees of a
# frozen database. The production-image job checks a real one.
RSpec.describe 'The health check', type: :request do
  # The check throws its connection away, and the transaction around an
  # example would go with it. This example writes nothing.
  self.use_transactional_tests = false

  it 'answers 503 in its time limit when the database stops answering, and then recovers' do
    # Naming the class loads it, so stub_const finds the real one.
    stub_const("#{HealthController}::TIMEOUT", 0.5)
    connection = ActiveRecord::Base.connection
    # A query with a bound value, here the limit, leaves a prepared
    # statement on the connection, as the pages do in production.
    expect(connection.prepared_statements).to be true
    Document.limit(1).to_a
    raw = connection.raw_connection
    allow(raw).to receive(:exec_params) { sleep 3 }
    allow(raw).to receive(:query) { sleep 3 }
    allow(raw).to receive(:async_exec) { sleep 3 }

    started = Time.now
    get '/healthz'
    expect(response).to have_http_status(:service_unavailable)
    expect(Time.now - started).to be < 2
    expect(raw).to be_finished
    expect(ActiveRecord::Base.connection_pool.connections).not_to include(connection)

    get '/healthz'
    expect(response).to have_http_status(:ok)
  end
end
