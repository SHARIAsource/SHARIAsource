# The web server. The image starts puma with this file, and `rails server`
# reads it too.

# One thread, so a process serves one request at a time, as it did under
# unicorn. Nobody has checked the app for thread safety.
threads 1, 1

# The rest is for the image. Development and the browser tests in CI run
# one process on the port `rails server` picks.
if ENV['RAILS_ENV'] == 'production'
  # WEB_CONCURRENCY worker processes, 2 when it is unset. At least 1:
  # config/initializers/timeout.rb stops a process after a request times
  # out, and puma starts a worker again but not itself.
  workers Integer(ENV.fetch('WEB_CONCURRENCY', 2))

  # Load the app once, before the workers fork from it.
  preload_app!

  # The load balancer's health check calls this port.
  bind 'tcp://0.0.0.0:8080'

  # A worker takes a connection only when it is free to serve it, so the
  # kernel gives each request to an idle worker, as under unicorn. This
  # also turns keep-alive off, which unicorn never had. Without this
  # line a busy worker can take more connections, and they wait behind
  # its request while another worker is idle. The cost, in the words of
  # puma's docs: a slow client occupies a worker while it sends its
  # request. unicorn had that cost too, up to its 30-second kill.
  queue_requests false

  # ECS stops a task with SIGTERM. puma finishes the requests in flight
  # either way. This makes it exit with status 0 afterwards, as unicorn
  # did. Without it puma 8 raises SIGTERM again once it has stopped, and
  # exits with status 143.
  raise_exception_on_sigterm false
end
