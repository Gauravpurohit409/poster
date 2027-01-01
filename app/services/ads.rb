module Ads
  # Demo connections never get an HTTP client, whatever the caller does.
  def self.client_for(connection)
    connection.demo? ? DemoClient.new : Meta::MarketingClient.new(connection.access_token)
  end
end
