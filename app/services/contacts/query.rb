module Contacts
  class Query
    PER_PAGE = [ 10, 25, 50 ].freeze
    Result = Struct.new(:records, :total, :page, :per, :pages, keyword_init: true)

    def self.call(params:, user: nil, project: nil)
      new(user: user, project: project, params: params).call
    end

    def initialize(params:, user: nil, project: nil)
      @project = Project.resolve_scope(user: user, project: project)
      @user = user || @project&.owner
      @params = params
    end

    def call
      scope = filtered_scope
      total = scope.except(:includes, :preload, :eager_load).distinct.count
      page = [ @params[:page].to_i, 1 ].max
      per = PER_PAGE.include?(@params[:per].to_i) ? @params[:per].to_i : 25
      pages = [ (total.to_f / per).ceil, 1 ].max
      page = pages if page > pages
      records = scope.order(Arel.sql("contacts.name ASC NULLS LAST"), :phone_number)
        .offset((page - 1) * per)
        .limit(per)
        .preload(:tags, :contact_lists, :contact_attributes)

      Result.new(records: records, total: total, page: page, per: per, pages: pages)
    end

    def filtered_scope
      scope = @project.contacts
      scope = apply_search(scope)
      scope = apply_list(scope)
      apply_filters(scope)
    end

    private

    def apply_search(scope)
      query = @params[:q].to_s.strip
      return scope if query.blank?

      like = "%#{ActiveRecord::Base.sanitize_sql_like(query)}%"
      scope.where("contacts.name ILIKE :q OR contacts.first_name ILIKE :q OR contacts.last_name ILIKE :q OR contacts.phone_number ILIKE :q OR contacts.username ILIKE :handle OR contacts.source ILIKE :q", q: like, handle: "%#{ActiveRecord::Base.sanitize_sql_like(query.delete_prefix("@"))}%")
    end

    def apply_list(scope)
      return scope if @params[:list_id].blank?

      scope.joins(:list_members).where(list_members: { contact_list_id: @params[:list_id] })
    end

    def apply_filters(scope)
      conditions.each do |condition|
        scope = apply_condition(scope, condition)
      end
      scope
    end

    def conditions
      raw = @params[:filters]
      parsed = case raw
      when String
        JSON.parse(raw) rescue []
      when Array
        raw
      else
        []
      end
      Array(parsed).filter_map do |row|
        next unless row.respond_to?(:[])

        field = row[:field] || row["field"]
        next if field.blank?

        {
          field: field.to_s,
          op: (row[:op] || row["op"]).to_s,
          value: row[:value] || row["value"],
          key: row[:key] || row["key"]
        }
      end
    end

    def apply_condition(scope, condition)
      case condition[:field]
      when "tags"
        apply_tag(scope, condition)
      when "created_at"
        apply_date(scope, "contacts.created_at", condition)
      when "last_seen_at"
        apply_date(scope, "contacts.last_seen_at", condition)
      when "opted_in"
        apply_opted_in(scope, condition)
      when "blocked"
        apply_blocked(scope, condition)
      when "list"
        apply_list_condition(scope, condition)
      when "attribute"
        apply_attribute(scope, condition)
      else
        scope
      end
    end

    def apply_tag(scope, condition)
      name = condition[:value].to_s.strip
      return scope if name.blank?

      tagged = Contact.joins(:tags).where(tags: { project_id: @project.id }).where("LOWER(tags.name) = ?", name.downcase)
      if condition[:op] == "excludes"
        scope.where.not(id: tagged.select(:id))
      else
        scope.where(id: tagged.select(:id))
      end
    end

    def apply_date(scope, column, condition)
      date = parse_date(condition[:value])
      return scope if date.nil?

      case condition[:op]
      when "before"
        scope.where("#{column} < ?", date.beginning_of_day)
      when "after"
        scope.where("#{column} >= ?", date.beginning_of_day)
      else
        scope.where(column => date.all_day)
      end
    end

    def apply_opted_in(scope, condition)
      wanted = ActiveModel::Type::Boolean.new.cast(condition[:value])
      opted_in = consent_matches(Consent.where(project_id: @project.id, revoked_at: nil))
      opted_out = consent_matches(Consent.where(project_id: @project.id).where.not(revoked_at: nil))
      if wanted
        scope.merge(opted_in).where.not(id: @project.contacts.merge(opted_out).select(:id))
      else
        scope.merge(opted_out)
      end
    end

    # Contacts matched to consent records by number or BSUID. A NULL in the list
    # would make NOT IN match nothing, so both lists leave them out.
    def consent_matches(consents)
      Contact.where(phone_number: consents.where.not(phone_number: nil).select(:phone_number))
        .or(Contact.where(bsuid: consents.where.not(bsuid: nil).select(:bsuid)))
    end

    def apply_blocked(scope, condition)
      wanted = ActiveModel::Type::Boolean.new.cast(condition[:value])
      wanted ? scope.where.not(blocked_at: nil) : scope.where(blocked_at: nil)
    end

    def apply_list_condition(scope, condition)
      list_id = condition[:value].to_i
      return scope if list_id <= 0

      member_ids = ListMember.where(contact_list_id: list_id).select(:contact_id)
      if condition[:op] == "excludes"
        scope.where.not(id: member_ids)
      else
        scope.where(id: member_ids)
      end
    end

    def apply_attribute(scope, condition)
      key = condition[:key].to_s.strip
      value = condition[:value].to_s.strip
      return scope if key.blank?

      matches = ContactAttribute.where("LOWER(key) = ?", key.downcase)
      matches = matches.where("value ILIKE ?", value) if value.present?
      scope.where(id: matches.select(:contact_id))
    end

    def parse_date(value)
      Date.parse(value.to_s)
    rescue ArgumentError, TypeError
      nil
    end
  end
end
