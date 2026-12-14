# Ends a request that runs longer than 30 seconds. unicorn kept the same
# limit by killing the worker, and the client got no answer. rack-timeout
# raises in the request instead, and Rails answers 500.
#
# The limit covers the time the app takes. unicorn's kill also covered the
# time a worker took to receive the request and to send the answer. puma
# gives a client 30 seconds to send the request line and headers, but has
# no total limit on a body or an answer that a client keeps trickling.
#
# Production only, so a debugger or a slow spec is never cut short.
if Rails.env.production?
  Rails.application.config.middleware.insert_after(
    ActionDispatch::RequestId, Rack::Timeout,
    service_timeout: 30,
    # Would also drop a request that waited too long in a queue, going by
    # its X-Request-Start header. unicorn had no such limit, and a client
    # can send that header.
    wait_timeout: false,
    # The exception lands wherever the request happens to be, and nobody
    # has checked what that can leave half done. So the worker gets
    # SIGTERM after one timeout. puma lets it send the 500, then starts a
    # new worker, as unicorn started one after a kill. A request that the
    # exception does not end is cut off when puma kills the worker, about
    # 30 seconds later.
    term_on_timeout: 1
  )

  # By default it logs two lines for every request. Log the timeouts only.
  Rack::Timeout::Logger.level = Logger::ERROR
end
