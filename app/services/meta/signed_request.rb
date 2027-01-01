module Meta
  # The signed_request Meta posts to the deauthorize and data deletion callbacks:
  # an HMAC of the payload with the app secret, then the payload.
  module SignedRequest
    module_function

    # The payload, or nil when the signature does not check out.
    def parse(raw)
      encoded_signature, encoded_payload = raw.to_s.split(".", 2)
      secret = ENV["META_APP_SECRET"].to_s
      return nil if encoded_signature.blank? || encoded_payload.blank? || secret.blank?

      signature = Base64.urlsafe_decode64(encoded_signature)
      expected = OpenSSL::HMAC.digest("SHA256", secret, encoded_payload)
      return nil unless signature.bytesize == expected.bytesize &&
                        ActiveSupport::SecurityUtils.secure_compare(signature, expected)

      payload = JSON.parse(Base64.urlsafe_decode64(encoded_payload))
      payload if payload.is_a?(Hash)
    rescue ArgumentError, JSON::ParserError
      nil
    end
  end
end
