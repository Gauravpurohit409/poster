module Webhooks
  class DataDeletionController < ApplicationController
    skip_before_action :authenticate_user!
    skip_before_action :verify_authenticity_token

    def create
      payload = Meta::SignedRequest.parse(params[:signed_request])
      if payload.nil?
        head :bad_request
        return
      end

      Ads::MetaUserRemoval.delete(payload["user_id"])
      record = DataDeletionRequest.create!(meta_user_id: payload["user_id"])
      render json: {
        url: webhooks_data_deletion_status_url(code: record.confirmation_code),
        confirmation_code: record.confirmation_code
      }
    end
  end
end
