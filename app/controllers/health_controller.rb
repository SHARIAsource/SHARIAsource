# The ALB's health check target. Plain ActionController::Base so nothing in
# ApplicationController (sessions, impressions) runs for it.
class HealthController < ActionController::Base
  # Seconds to wait for the database. A database that stops answering on an
  # open connection, as a frozen host does, is not limited by connect_timeout,
  # and without this the check waits until unicorn kills the worker (see #152).
  TIMEOUT = 3

  def show
    Timeout.timeout(TIMEOUT) { ActiveRecord::Base.connection.select_value('SELECT 1') }
    render plain: 'ok'
  rescue Timeout::Error
    # A query cut short still waits on its connection, so no later request
    # may use it. The next one opens a new connection.
    ActiveRecord::Base.connection_pool.connections
                      .select { |connection| connection.owner == Thread.current }.each(&:throw_away!)
    render plain: 'database unavailable', status: :service_unavailable
  rescue ActiveRecord::ActiveRecordError, PG::Error
    render plain: 'database unavailable', status: :service_unavailable
  end
end
