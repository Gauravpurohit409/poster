module Webhooks
  # Meta calls this when a Facebook user removes the app.
  class DeauthorizeController < ApplicationController
    skip_before_action :authenticate_user!
    skip_before_action :verify_authenticity_token

    def create
      payload = Meta::SignedRequest.parse(params[:signed_request])
      return head :bad_request if payload.nil?

      Ads::MetaUserRemoval.deauthorize(payload["user_id"])
      head :ok
    end
  end
end
