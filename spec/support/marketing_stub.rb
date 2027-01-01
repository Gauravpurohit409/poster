require "faraday"

# A pretend Marketing API. Requests from Meta::MarketingClient are answered here
# and recorded, so no spec can reach Meta.
class FakeMarketingApi
  Call = Struct.new(:verb, :path, :params, :body, keyword_init: true)

  attr_reader :calls

  def initialize
    @calls = []
    @failures = []
    @responses = []
    @next_id = 1000
  end

  # Makes the next matching requests fail with a Graph error.
  def fail_on(verb, pattern, message: "Invalid parameter", code: 100, subcode: nil, times: 1)
    error = { "message" => message, "type" => "OAuthException", "code" => code, "fbtrace_id" => "trace1" }
    error["error_subcode"] = subcode if subcode
    @failures << { verb: verb, pattern: pattern, body: { "error" => error }, status: 400, times: times }
  end

  def respond(verb, pattern, body)
    @responses.unshift({ verb: verb, pattern: pattern, body: body })
  end

  def requests(verb, pattern)
    calls.select { |call| call.verb == verb && pattern === call.path }
  end

  def writes
    calls.reject { |call| call.verb == :get }
  end

  def connection
    stubs = Faraday::Adapter::Test::Stubs.new
    %i[get post delete].each do |verb|
      stubs.public_send(verb, /.*/) { |env| handle(verb, env) }
    end
    Faraday.new(url: "https://graph.facebook.com/test") do |builder|
      builder.request :json
      builder.response :json, content_type: /\bjson$/
      builder.adapter :test, stubs
    end
  end

  private

  def handle(verb, env)
    path = env.url.path.delete_prefix("/test").delete_prefix("/")
    body = env.body.present? ? JSON.parse(env.body) : {}
    call = Call.new(verb: verb, path: path, params: Rack::Utils.parse_nested_query(env.url.query), body: body)
    calls << call

    failure = @failures.find { |entry| entry[:verb] == verb && entry[:pattern] === path && entry[:times].positive? }
    if failure
      failure[:times] -= 1
      return json(failure[:status], failure[:body])
    end

    custom = @responses.find { |entry| entry[:verb] == verb && entry[:pattern] === path }
    return json(200, custom[:body].respond_to?(:call) ? custom[:body].call(call) : custom[:body]) if custom

    json(200, default_for(call))
  end

  def json(status, body)
    [ status, { "Content-Type" => "application/json" }, body.to_json ]
  end

  def default_for(call)
    case [ call.verb, call.path ]
    in [ :get, "oauth/access_token" ] then { access_token: "ads-token" }
    in [ :get, "debug_token" ] then { data: { user_id: "900", expires_at: 60.days.from_now.to_i } }
    in [ :get, "me" ] then { client_business_id: "4242" }
    in [ :get, "me/adaccounts" ] then { data: [ { name: "Northwind ads", account_id: "555" } ] }
    in [ :get, "me/accounts" ] then { data: [ { id: "777", name: "Northwind Grocery" } ] }
    in [ :get, /\Aact_\d+\z/ ]
      { name: "Northwind ads", account_status: 1, currency: "INR", timezone_name: "Asia/Kolkata", funding_source: "99", min_daily_budget: 9000 }
    in [ :get, /\/(campaigns|adsets|ads)\z/ ] then { data: [] }
    in [ :post, /\/adimages\z/ ] then { images: { bytes: { hash: "imagehash1" } } }
    in [ :post, /\/(campaigns|adsets|adcreatives|ads)\z/ ] then { id: (@next_id += 1).to_s }
    in [ :get, /\/previews\z/ ]
      { data: [ { body: %(<iframe src="https://www.facebook.com/ads/api/preview_iframe.php?d=abc&amp;t=1" width="320"></iframe>) } ] }
    in [ :get, "" ]
      call.params["ids"].split(",").index_with { { effective_status: "PENDING_REVIEW" } }
    in [ :get, /\/insights\z/ ] then { data: [] }
    in [ :get, /\A\d+\z/ ] then { id: call.path, name: "Northwind Grocery" }
    else { success: true }
    end
  end
end

module MarketingStub
  def fake_marketing_api
    api = FakeMarketingApi.new
    connection = api.connection
    allow_any_instance_of(Meta::MarketingClient).to receive(:connection).and_return(connection)
    api
  end
end

RSpec.configure { |config| config.include MarketingStub }
