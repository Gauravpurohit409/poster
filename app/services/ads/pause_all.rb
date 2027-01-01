module Ads
  # Stops every ad that could still spend, before the project loses the means to:
  # ads or WhatsApp disconnect, a number change, or project deletion.
  module PauseAll
    Result = Struct.new(:paused, :failed) do
      # The failures that keeping this connection could still fix. Ads on another
      # ad account are out of its reach, so they must not hold it in place.
      def retryable(connection)
        failed.select { |ad| connection && ad.ad_account_id == connection.ad_account_id }
      end

      def failure_message
        return if failed.empty?

        names = failed.map { |ad| "“#{ad.name}”" }.to_sentence
        "Poster could NOT pause #{names}. #{failed.one? ? "It is" : "They are"} still spending your money. Pause #{failed.one? ? "it" : "them"} in Ads Manager now."
      end

      def ads_manager_url
        failed.first&.ads_manager_url
      end
    end

    module_function

    def call(project, ads: nil)
      AdsConnection.locked_for(project) do
        scope = ads || project.ads.may_be_spending
        paused, failed = scope.to_a.partition { |ad| Publisher.new(ad).pause }
        Result.new(paused, failed)
      end
    end
  end
end
