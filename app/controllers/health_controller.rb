# The ALB's health check target. Plain ActionController::Base so nothing in
# ApplicationController (sessions, impressions) runs for it.
class HealthController < ActionController::Base
  # Seconds to wait for the database. A database that stops answering on an
  # open connection, as a frozen host does, is not limited by connect_timeout,
  # and without this the check waits for the 30-second request limit (see
  # #152).
  TIMEOUT = 3

  def show
    Timeout.timeout(TIMEOUT) { ActiveRecord::Base.connection.select_value('SELECT 1') }
    render plain: 'ok'
  rescue Timeout::Error
    # A query cut short still waits on its connection, so no later request
    # may use it. The next one opens a new connection. throw_away! closes
    # the socket and forgets the prepared statements without a DEALLOCATE.
    # Do not ask for raw_connection here: it checks the connection with a
    # query first, and that waits on the database again.
    ActiveRecord::Base.connection_pool.connections.each do |connection|
      next unless connection.owner == Thread.current

      connection.throw_away!
    end
    render plain: 'database unavailable', status: :service_unavailable
  rescue ActiveRecord::ActiveRecordError, PG::Error
    render plain: 'database unavailable', status: :service_unavailable
  end
end
