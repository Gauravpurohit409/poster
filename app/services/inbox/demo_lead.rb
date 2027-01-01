module Inbox
  # A made-up Click-to-WhatsApp lead for demo workspaces, shaped like Meta's
  # webhook and run through the same processing. Nothing reaches Meta.
  class DemoLead
    NAMES = [ "Asha Menon", "Ravi Kapoor", "Neha Iyer", "Sameer Khan", "Priya Nair" ].freeze
    HEADLINE = "Weekend offer: message us on WhatsApp".freeze
    TEXT = "Hi, I saw your ad. Can you tell me more?".freeze

    def self.call(account:, username_only: false)
      new(account: account, username_only: username_only).call
    end

    def initialize(account:, username_only:)
      @account = account
      @username_only = username_only
    end

    def call
      raise ArgumentError, "Sample leads are only available in demo mode." unless @account.demo_mode?

      ApplyInboundMessages.call(payload, @account)
    end

    private

    def payload
      name = NAMES.sample
      bsuid = "US.demo#{SecureRandom.hex(8)}"
      # 555-0100 to 555-0199 are reserved for fiction.
      phone = @username_only ? nil : "120255501#{format("%02d", SecureRandom.random_number(100))}"
      profile = { "name" => name }
      profile["username"] = "#{name.parameterize(separator: ".")}.#{SecureRandom.hex(2)}" if @username_only

      {
        "field" => "messages",
        "value" => {
          "contacts" => [ { "profile" => profile, "wa_id" => phone, "user_id" => bsuid }.compact ],
          "messages" => [
            {
              "from" => phone,
              "from_user_id" => bsuid,
              "id" => "wamid.demo.lead.#{SecureRandom.hex(12)}",
              "timestamp" => Time.current.to_i.to_s,
              "type" => "text",
              "text" => { "body" => TEXT },
              "referral" => {
                "source_id" => "demo-ad-120210000000000001",
                "source_type" => "ad",
                "headline" => HEADLINE,
                "ctwa_clid" => "demo-#{SecureRandom.hex(12)}"
              }
            }.compact
          ]
        }
      }
    end
  end
end
