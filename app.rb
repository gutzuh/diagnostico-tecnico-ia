require "json"
require "time"
require_relative "security"
require "sinatra"
require "sequel"
require_relative "anomaly_detector"

set :bind, "0.0.0.0"
set :port, 4567
set :show_exceptions, false
MAX_REQUEST_BODY_BYTES = 16 * 1024
ADMIN_TOKEN = ENV.fetch("ADMIN_TOKEN", "")

DB = Sequel.connect(ENV.fetch("DATABASE_URL", "postgres://diagnostics:diagnostics_dev@localhost:5441/diagnostics"), max_connections: 5, pool_timeout: 10)
DB.extension :connection_validator
DB.pool.connection_validation_timeout = -1

DB.create_table? :readings do
  primary_key :id
  String :equipment_id, null: false, size: 100
  String :metric, null: false, size: 40
  Float :value, null: false
  String :unit, null: false, size: 24
  DateTime :recorded_at, null: false
  DateTime :created_at, null: false, default: Sequel::CURRENT_TIMESTAMP
  index [:equipment_id, :metric, :recorded_at]
end

readings = DB[:readings]
if readings.where(equipment_id: "motor-demo-01", metric: "temperature").count.zero?
  now = Time.now.utc
  [59.8, 60.2, 60.1, 59.9, 60.4, 60.0, 92.0].each_with_index do |value, index|
    readings.insert(equipment_id: "motor-demo-01", metric: "temperature", value: value, unit: "°C", recorded_at: now - (7 - index) * 3600)
  end
end

helpers do
  def json_body
    request.body.rewind
    raw_body = request.body.read(MAX_REQUEST_BODY_BYTES + 1)
    if RequestSecurity.oversized?(request.content_length, raw_body.bytesize)
      halt 413, { "Content-Type" => "application/json" }, JSON.generate(error: "Request body exceeds 16 KiB")
    end
    parsed = JSON.parse(raw_body)
    halt 400, { "Content-Type" => "application/json" }, JSON.generate(error: "Request body must be a JSON object") unless parsed.is_a?(Hash)
    parsed
  rescue JSON::ParserError
    halt 400, { "Content-Type" => "application/json" }, JSON.generate(error: "Malformed JSON")
  end

  def json_response(value, status_code = 200)
    content_type :json
    status status_code
    JSON.generate(value)
  end
end

before do
  content_type :json
  next unless request.post? && ["/api/readings", "/api/analyze"].include?(request.path_info)

  if ADMIN_TOKEN.empty?
    halt 503, JSON.generate(error: "ADMIN_TOKEN is not configured")
  end
  unless RequestSecurity.valid_bearer_token?(request.env["HTTP_AUTHORIZATION"], ADMIN_TOKEN)
    halt 401, JSON.generate(error: "Bearer token required")
  end
end

get "/health" do
  DB.test_connection
  json_response(status: "ok")
rescue Sequel::DatabaseError
  json_response({ status: "unavailable" }, 503)
end

get "/api/readings" do
  dataset = readings_dataset
  dataset = dataset.where(equipment_id: params["equipment_id"]) if params["equipment_id"]
  dataset = dataset.where(metric: params["metric"]) if params["metric"]
  limit = [[Integer(params.fetch("limit", "100")), 1].max, 500].min
  json_response(dataset.order(Sequel.desc(:recorded_at)).limit(limit).all.map { |row| serialize_reading(row) })
rescue ArgumentError
  json_response({ error: "limit must be an integer" }, 400)
end

post "/api/readings" do
  input = json_body
  equipment_id = input["equipment_id"].to_s.strip
  metric = input["metric"].to_s
  value = input["value"]
  unless equipment_id.match?(/\A[a-zA-Z0-9._-]{1,100}\z/) && AnomalyDetector::METRICS.key?(metric) && value.is_a?(Numeric) && value.finite?
    return json_response({ error: "equipment_id, supported metric and finite numeric value are required" }, 400)
  end
  expected_unit = AnomalyDetector::METRICS.fetch(metric)[:unit]
  unit = input.fetch("unit", expected_unit).to_s
  return json_response({ error: "unit must be #{expected_unit} for #{metric}" }, 400) unless unit == expected_unit

  recorded_at = input["recorded_at"] ? Time.iso8601(input["recorded_at"]).utc : Time.now.utc
  id = readings.insert(equipment_id: equipment_id, metric: metric, value: value.to_f, unit: unit, recorded_at: recorded_at)
  json_response(serialize_reading(readings.where(id: id).first), 201)
rescue ArgumentError
  json_response({ error: "recorded_at must be a valid ISO-8601 timestamp" }, 400)
end

post "/api/analyze" do
  input = json_body
  equipment_id = input["equipment_id"].to_s.strip
  metric = input["metric"].to_s
  value = input["value"]
  unless !equipment_id.empty? && AnomalyDetector::METRICS.key?(metric) && value.is_a?(Numeric) && value.finite?
    return json_response({ error: "equipment_id, supported metric and finite numeric value are required" }, 400)
  end
  baseline = readings.where(equipment_id: equipment_id, metric: metric)
    .order(Sequel.desc(:recorded_at)).limit(100).select_map(:value)
  result = AnomalyDetector.analyze(value: value.to_f, metric: metric, baseline: baseline)
  result[:equipment_id] = equipment_id
  result[:analyzed_at] = Time.now.utc.iso8601
  json_response(result)
rescue ArgumentError => error
  json_response({ error: error.message }, 400)
end

not_found do
  json_response({ error: "Not found" }, 404)
end

error do
  warn "diagnostic-api error: #{env['sinatra.error'].class}: #{env['sinatra.error'].message}"
  json_response({ error: "Internal server error" }, 500)
end


def readings_dataset
  DB[:readings]
end

def serialize_reading(row)
  row && { id: row[:id], equipment_id: row[:equipment_id], metric: row[:metric], value: row[:value], unit: row[:unit], recorded_at: row[:recorded_at].utc.iso8601 }
end
