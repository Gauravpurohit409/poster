module Profiles
  class ApplyUsernameUpdate
    def self.call(payload)
      new(payload).call
    end

    def initialize(payload)
      @payload = payload
    end

    def call
      account = AccountMatch.call(@payload)
      return if account.nil?

      profile = WhatsappProfile.ensure_for(account)
      status = value["status"].to_s
      context = value["context"].to_s.presence

      if status == "deleted"
        profile.update!(username: nil, username_status: "deleted", username_context: context)
      else
        profile.update!(
          username: value["username"].presence || profile.username,
          username_status: status.presence || profile.username_status,
          username_context: context
        )
      end
    end

    private

    def value
      @value ||= @payload["value"].is_a?(Hash) ? @payload["value"] : {}
    end
  end
end
