module Campaigns
  class RecipientQuery
    FUNNELS = %w[overview sent delivered read replied failed].freeze
    STATUSES = CampaignRecipient::STATUSES
    PER_PAGE_OPTIONS = [ 10, 25, 50 ].freeze
    DEFAULT_PER_PAGE = 25

    attr_reader :campaign, :funnel, :status, :q, :page, :per_page

    def initialize(campaign, params = {})
      @campaign = campaign
      @funnel = FUNNELS.include?(params[:funnel].to_s) ? params[:funnel].to_s : "overview"
      @status = STATUSES.include?(params[:status].to_s) ? params[:status].to_s : nil
      @q = params[:q].to_s.strip
      requested_per = params[:per].to_i
      @per_page = PER_PAGE_OPTIONS.include?(requested_per) ? requested_per : DEFAULT_PER_PAGE
      @page = [ params[:page].to_i, 1 ].max
    end

    def relation
      scope = campaign.recipients.order(:id)
      scope = apply_funnel(scope)
      scope = scope.where(status: status) if status.present?
      scope = apply_search(scope) if q.present?
      scope
    end

    def paginated
      relation.offset((page - 1) * per_page).limit(per_page)
    end

    def total_count
      @total_count ||= relation.count
    end

    def total_pages
      [ (total_count.to_f / per_page).ceil, 1 ].max
    end

    def range_start
      return 0 if total_count.zero?

      ((page - 1) * per_page) + 1
    end

    def range_end
      [ page * per_page, total_count ].min
    end

    def filter_params
      {
        funnel: (funnel unless funnel == "overview"),
        status: status,
        q: q.presence,
        per: (per_page unless per_page == DEFAULT_PER_PAGE)
      }.compact
    end

    private

    def apply_funnel(scope)
      case funnel
      when "sent"
        scope.where("sent_at IS NOT NULL OR status IN (?)", %w[sent delivered read])
      when "delivered"
        scope.where("delivered_at IS NOT NULL OR status IN (?)", %w[delivered read])
      when "read"
        scope.where("read_at IS NOT NULL OR status = ?", "read")
      when "failed"
        scope.where(status: "failed")
      when "replied"
        phones = Campaigns::Results.replied_phones(campaign)
        phones.any? ? scope.where(phone_number: phones) : scope.none
      else
        scope
      end
    end

    def apply_search(scope)
      pattern = "%#{ActiveRecord::Base.sanitize_sql_like(q)}%"
      digits = q.gsub(/\D/, "")
      clauses = [ "campaign_recipients.phone_number ILIKE :pattern", "campaign_recipients.parameters::text ILIKE :pattern" ]
      binds = { pattern: pattern }

      if digits.present?
        clauses << "campaign_recipients.phone_number LIKE :digits"
        binds[:digits] = "%#{ActiveRecord::Base.sanitize_sql_like(digits)}%"
      end

      named_phones = phones_matching_contact_name(pattern)
      if named_phones.any?
        clauses << "campaign_recipients.phone_number IN (:named_phones)"
        binds[:named_phones] = named_phones
      end

      scope.where(clauses.join(" OR "), binds)
    end

    def phones_matching_contact_name(pattern)
      return [] unless defined?(Contact) && Contact.table_exists?

      Contact.where(project_id: campaign.project_id).where("name ILIKE ?", pattern).limit(500).pluck(:phone_number)
    rescue StandardError
      []
    end
  end
end
