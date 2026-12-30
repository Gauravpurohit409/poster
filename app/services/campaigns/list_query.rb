module Campaigns
  class ListQuery
    PER_PAGE_OPTIONS = [ 10, 25, 50 ].freeze
    DEFAULT_PER_PAGE = 25
    STATUS_FILTERS = %w[draft scheduled active completed paused stopped failed].freeze
    RANGE_PRESETS = %w[today 7d 30d custom].freeze
    SORT_COLUMNS = %w[name template created_at status audience delivered sent read replies].freeze
    KPI_WINDOW_DAYS = 30
    ACTIVE_STATUSES = %w[running active].freeze

    Result = Struct.new(
      :campaigns,
      :total_count,
      :page,
      :per_page,
      :total_pages,
      :range_start,
      :range_end,
      :query,
      :status,
      :range,
      :from,
      :to,
      :sort,
      :direction,
      :status_counts,
      :kpi,
      :workspace_has_campaigns,
      :filters_applied,
      keyword_init: true
    )

    def initialize(user, params = nil, project: nil, **filters)
      @user = user
      @project = Project.resolve_scope(user: user, project: project)
      @params = params.presence || filters
    end

    def call
      filtered = apply_filters(base_scope)
      total_count = filtered.count
      page = normalized_page(total_count)
      campaigns = paginate(sort_scope(with_replies(filtered.eager_load(:template))), page)

      Result.new(
        campaigns: campaigns,
        total_count: total_count,
        page: page,
        per_page: per_page,
        total_pages: [ (total_count.to_f / per_page).ceil, 1 ].max,
        range_start: total_count.zero? ? 0 : ((page - 1) * per_page) + 1,
        range_end: [ page * per_page, total_count ].min,
        query: query,
        status: status,
        range: range,
        from: from_date,
        to: to_date,
        sort: sort,
        direction: direction,
        status_counts: status_counts,
        kpi: kpi,
        workspace_has_campaigns: @project.campaigns.exists?,
        filters_applied: filters_applied?
      )
    end

    private

    def base_scope
      @project.campaigns
    end

    def apply_filters(scope)
      scope = apply_search(scope)
      scope = apply_status(scope)
      apply_dates(scope)
    end

    def apply_search(scope)
      return scope if query.blank?

      pattern = "%#{ActiveRecord::Base.sanitize_sql_like(query)}%"
      scope.where("campaigns.name ILIKE ?", pattern)
    end

    def apply_status(scope)
      return scope if status.blank?

      if status == "active"
        scope.where(status: ACTIVE_STATUSES)
      else
        scope.where(status: status)
      end
    end

    def apply_dates(scope)
      start_at, end_at = date_bounds
      scope = scope.where("campaigns.created_at >= ?", start_at) if start_at
      scope = scope.where("campaigns.created_at <= ?", end_at) if end_at
      scope
    end

    def date_bounds
      case range
      when "today"
        [ Time.zone.today.beginning_of_day, Time.zone.today.end_of_day ]
      when "7d"
        [ 7.days.ago.beginning_of_day, Time.zone.now.end_of_day ]
      when "30d"
        [ 30.days.ago.beginning_of_day, Time.zone.now.end_of_day ]
      when "custom"
        start_at = from_date&.beginning_of_day
        end_at = to_date&.end_of_day
        [ start_at, end_at ]
      else
        [ nil, nil ]
      end
    end

    def with_replies(scope)
      scope
        .select("campaigns.*, COALESCE(campaign_replies.replies_count, 0) AS replies_count")
        .joins(reply_join_sql)
    end

    def reply_join_sql
      project_id = Integer(@project.id)
      <<~SQL.squish
        LEFT JOIN (
          SELECT campaign_recipients.campaign_id,
                 COUNT(DISTINCT campaign_recipients.id) AS replies_count
          FROM campaign_recipients
          INNER JOIN campaigns ON campaigns.id = campaign_recipients.campaign_id
          INNER JOIN whatsapp_accounts ON whatsapp_accounts.project_id = campaigns.project_id
          INNER JOIN inbound_messages
            ON inbound_messages.whatsapp_account_id = whatsapp_accounts.id
           AND inbound_messages.from_number = campaign_recipients.phone_number
           AND inbound_messages.received_at >= COALESCE(campaigns.started_at, campaigns.created_at)
          WHERE campaigns.project_id = #{project_id}
          GROUP BY campaign_recipients.campaign_id
        ) campaign_replies ON campaign_replies.campaign_id = campaigns.id
      SQL
    end

    def sort_scope(scope)
      direction_sql = direction == "asc" ? "ASC" : "DESC"
      ordered = case sort
      when "name"
        scope.order(Arel.sql("campaigns.name #{direction_sql}"))
      when "template"
        scope.order(Arel.sql("templates.name #{direction_sql}"))
      when "status"
        scope.order(Arel.sql("campaigns.status #{direction_sql}"))
      when "audience"
        scope.order(Arel.sql("campaigns.total_recipients #{direction_sql}"))
      when "delivered"
        scope.order(Arel.sql("campaigns.delivered_count #{direction_sql}"))
      when "sent"
        scope.order(Arel.sql("campaigns.sent_count #{direction_sql}"))
      when "read"
        scope.order(Arel.sql("campaigns.read_count #{direction_sql}"))
      when "replies"
        scope.order(Arel.sql("COALESCE(campaign_replies.replies_count, 0) #{direction_sql}"))
      else
        scope.order(Arel.sql("campaigns.created_at #{direction_sql}"))
      end

      ordered.order(Arel.sql("campaigns.id DESC"))
    end

    def paginate(scope, page)
      scope.offset((page - 1) * per_page).limit(per_page)
    end

    def status_counts
      scoped = apply_dates(apply_search(base_scope))
      grouped = scoped.group(:status).count
      counts = STATUS_FILTERS.index_with { 0 }
      grouped.each do |stored, count|
        key = ACTIVE_STATUSES.include?(stored) ? "active" : stored
        counts[key] = counts.fetch(key, 0) + count if counts.key?(key)
      end
      counts["all"] = grouped.values.sum
      counts
    end

    def kpi
      window_start = KPI_WINDOW_DAYS.days.ago
      campaigns = @project.campaigns.where("campaigns.created_at >= ?", window_start)
      sent = campaigns.sum(:sent_count)
      delivered = campaigns.sum(:delivered_count)
      read = campaigns.sum(:read_count)
      replied = @project.inbound_messages.where("inbound_messages.received_at >= ?", window_start).count

      {
        window_days: KPI_WINDOW_DAYS,
        sent: sent,
        delivered: delivered,
        read: read,
        replied: replied,
        delivery_rate: rate(delivered, sent),
        read_rate: rate(read, delivered),
        reply_rate: rate(replied, delivered)
      }
    end

    def rate(numerator, denominator)
      return 0 if denominator.to_i <= 0

      ((numerator.to_f / denominator) * 100).round
    end

    def query
      @query ||= @params[:q].to_s.strip.presence
    end

    def status
      value = @params[:status].to_s
      STATUS_FILTERS.include?(value) ? value : nil
    end

    def range
      value = @params[:range].to_s
      RANGE_PRESETS.include?(value) ? value : nil
    end

    def from_date
      parse_date(@params[:from])
    end

    def to_date
      parse_date(@params[:to])
    end

    def parse_date(value)
      return if value.blank?

      Date.iso8601(value.to_s)
    rescue ArgumentError
      nil
    end

    def sort
      value = @params[:sort].to_s
      SORT_COLUMNS.include?(value) ? value : "created_at"
    end

    def direction
      requested = @params[:dir].to_s
      return requested if %w[asc desc].include?(requested)

      sort == "created_at" ? "desc" : "asc"
    end

    def per_page
      value = @params[:per].to_i
      PER_PAGE_OPTIONS.include?(value) ? value : DEFAULT_PER_PAGE
    end

    def normalized_page(total_count)
      page = [ @params[:page].to_i, 1 ].max
      total_pages = [ (total_count.to_f / per_page).ceil, 1 ].max
      [ page, total_pages ].min
    end

    def filters_applied?
      query.present? || status.present? || range.present?
    end
  end
end
