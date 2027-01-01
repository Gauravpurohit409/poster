module Ads
  # What happens when a Facebook user removes Poster or asks Meta to delete
  # their data. Both pause what is spending first, while a token may still work.
  module MetaUserRemoval
    SCRUBBED = {
      ad_account_id: nil, page_id: nil, instagram_user_id: nil, image_hash: nil,
      meta_campaign_id: nil, meta_adset_id: nil, meta_creative_id: nil, meta_ad_id: nil,
      effective_status: nil, review_feedback: [], impressions: 0, reach: 0, clicks: 0, conversations: 0, spend: 0,
      results_synced_at: nil, synced_at: nil
    }.freeze

    module_function

    # Keeps the chosen account and past results, but drops the token.
    def deauthorize(meta_user_id)
      connections_for(meta_user_id).each do |connection|
        next connection.drop_pending_signup! if only_pending?(connection, meta_user_id)

        AdsConnection.locked_for(connection.project) do
          pause(connection)
          connection.forget_token!
        end
      end
    end

    # Removes the connection and everything read from Meta. What the client typed
    # into their ads stays, since it is their own business data.
    def delete(meta_user_id)
      connections_for(meta_user_id).each do |connection|
        next connection.drop_pending_signup! if only_pending?(connection, meta_user_id)

        AdsConnection.locked_for(connection.project) do
          project = connection.project
          pause(connection)
          project.ads.where(demo: false).find_each do |ad|
            state = case ad.state
            when "creating" then "create_failed"
            when "publishing", "published" then ad.pause_error ? ad.state : "paused"
            else ad.state
            end
            ad.update_columns(SCRUBBED.merge(state: state, updated_at: Time.current))
          end
          connection.destroy!
        end
      end
    end

    # Their unfinished signup on a connection someone else made.
    def only_pending?(connection, meta_user_id)
      connection.meta_user_id.present? && connection.meta_user_id != meta_user_id.to_s
    end

    def connections_for(meta_user_id)
      id = meta_user_id.to_s
      return [] if id.blank?

      AdsConnection.where(demo: false, meta_user_id: id)
        .or(AdsConnection.where(demo: false).where("pending->>'meta_user_id' = ?", id))
        .includes(:project).to_a
    end

    def pause(connection)
      Ads::PauseAll.call(connection.project).failed.each do |ad|
        Rails.logger.error("Ad #{ad.id} could not be paused while removing a Meta user: #{ad.pause_error}")
      end
    end
  end
end
