module Ads
  # Ads run on the Facebook login of the member who connected them. When that
  # member leaves, becomes an agent or deletes their login, the project's ads
  # are paused and the token is dropped, and another manager has to reconnect.
  module ConnectorRemoval
    module_function

    # Returns what was and was not paused, or nil when the user had connected nothing.
    def call(user_id:, project_id: nil)
      results = connections_of(user_id, project_id).map { |connection| release(connection, user_id) }
      return if results.empty?

      PauseAll::Result.new(results.flat_map(&:paused), results.flat_map(&:failed))
    end

    def connections_of(user_id, project_id)
      scope = AdsConnection.where(connected_by_id: user_id)
        .or(AdsConnection.where("pending->>'connected_by_id' = ?", user_id.to_s))
      scope = scope.where(project_id: project_id) if project_id
      scope.includes(:project).to_a
    end

    def release(connection, user_id)
      # Only an unfinished signup of theirs; the saved connection is someone else's.
      if connection.connected_by_id != user_id
        connection.drop_pending_signup!
        return PauseAll::Result.new([], [])
      end

      AdsConnection.locked_for(connection.project) do
        result = PauseAll.call(connection.project)
        connection.update!(connected_by: nil)
        # Kept while something is still running, so a manager can retry the pause.
        connection.forget_token! if result.retryable(connection).empty?
        result
      end
    rescue StandardError => error
      Rails.logger.error("Ads of project #{connection.project_id} could not be released: #{error.class}: #{error.message}")
      PauseAll::Result.new([], connection.project.ads.may_be_spending.to_a)
    end
  end
end
