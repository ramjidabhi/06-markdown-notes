require 'prometheus/client'
require 'prometheus/client/formats/text'

PROMETHEUS_REGISTRY = Prometheus::Client.registry
HTTP_REQUESTS_TOTAL = PROMETHEUS_REGISTRY.counter(
  :http_requests_total,
  docstring: 'Total HTTP requests',
  labels: [:method, :route, :status_code]
)
HTTP_REQUEST_DURATION = PROMETHEUS_REGISTRY.histogram(
  :http_request_duration_seconds,
  docstring: 'HTTP request duration in seconds',
  labels: [:method, :route]
)
PROCESS_CPU_SECONDS = PROMETHEUS_REGISTRY.gauge(:process_cpu_seconds_total, docstring: 'Total user and system CPU time spent in seconds')
PROCESS_RSS_BYTES = PROMETHEUS_REGISTRY.gauge(:process_resident_memory_bytes, docstring: 'Resident memory size in bytes')
require 'sinatra'
require 'pg'
require 'json'

set :bind, '0.0.0.0'
set :port, 8006
set :public_folder, File.dirname(__FILE__) + '/public'

def get_connection
  retries = 5
  begin
    PG.connect(
      host: ENV['DB_HOST'] || 'postgres',
      dbname: ENV['DB_NAME'] || 'notesdb',
      user: ENV['DB_USER'] || 'notesuser',
      password: ENV['DB_PASS'] || 'notespass',
      port: (ENV['DB_PORT'] || 5432).to_i
    )
  rescue PG::ConnectionBad => e
    if retries > 0
      retries -= 1
      sleep 2
      retry
    else
      raise e
    end
  end
end

def init_db
  conn = get_connection
  conn.exec(<<-SQL)
    CREATE TABLE IF NOT EXISTS notes (
      id SERIAL PRIMARY KEY,
      title VARCHAR(255) NOT NULL,
      tag VARCHAR(50) DEFAULT 'general',
      content TEXT NOT NULL,
      created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
    );
  SQL
  conn.close
rescue => e
  puts "DB init error: #{e.message}"
end

init_db

before do
  content_type :json
end

get '/' do
  content_type :html
  send_file File.join(settings.public_folder, 'index.html')
end

get '/api/notes' do
  conn = get_connection
  tag = params['tag']
  
  if tag && !tag.empty?
    res = conn.exec_params("SELECT * FROM notes WHERE LOWER(tag) = LOWER($1) ORDER BY id DESC", [tag])
  else
    res = conn.exec("SELECT * FROM notes ORDER BY id DESC")
  end
  
  notes = res.map { |r| r }
  conn.close
  notes.to_json
end

post '/api/notes' do
  data = JSON.parse(request.body.read)
  title = data['title'].to_s.strip
  tag = data['tag'].to_s.strip
  tag = 'general' if tag.empty?
  content = data['content'].to_s

  if title.empty? || content.empty?
    status 400
    return { error: 'Title and content cannot be empty' }.to_json
  end

  conn = get_connection
  res = conn.exec_params(
    "INSERT INTO notes (title, tag, content) VALUES ($1, $2, $3) RETURNING *",
    [title, tag, content]
  )
  note = res.first
  conn.close

  status 201
  note.to_json
end

delete '/api/notes/:id' do
  id = params['id'].to_i
  conn = get_connection
  conn.exec_params("DELETE FROM notes WHERE id = $1", [id])
  conn.close
  { message: 'Note deleted' }.to_json
end

  before do
    @prom_start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end

  after do
    next if request.path_info == '/metrics'
    duration = Process.clock_gettime(Process::CLOCK_MONOTONIC) - (@prom_start || Process.clock_gettime(Process::CLOCK_MONOTONIC))
    route = env['sinatra.route']&.split(' ', 2)&.last || request.path_info
    HTTP_REQUESTS_TOTAL.increment(labels: { method: request.request_method, route: route, status_code: response.status.to_s })
    HTTP_REQUEST_DURATION.observe(duration, labels: { method: request.request_method, route: route })
  end

  get '/metrics' do
    t = Process.times
    PROCESS_CPU_SECONDS.set(t.utime + t.stime)
    if File.readable?('/proc/self/statm')
      PROCESS_RSS_BYTES.set(File.read('/proc/self/statm').split[1].to_i * 4096)
    end
    content_type 'text/plain; version=0.0.4; charset=utf-8'
    response['Content-Type'] = 'text/plain; version=0.0.4; charset=utf-8'
    Prometheus::Client::Formats::Text.marshal(PROMETHEUS_REGISTRY)
  end
