# Example Rack/Ruby instrumentation starting point.
require "prometheus/client"
require "prometheus/middleware/collector"
require "prometheus/middleware/exporter"
# In config.ru:
# use Prometheus::Middleware::Collector
# use Prometheus::Middleware::Exporter
