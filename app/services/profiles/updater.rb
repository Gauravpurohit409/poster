require "stringio"

module Profiles
  class Updater
    Result = Struct.new(:ok, :profile, :message, :transfer_required, keyword_init: true) do
      def ok? = ok
    end

    EMAIL = /\A[^@\s]+@[^@\s]+\.[^@\s]+\z/
    WEBSITE = /\Ahttps?:\/\/.+\z/i

    def self.update_field(account, field, value)
      new(account).update_field(field, value)
    end

    def self.update_picture(account, upload)
      new(account).update_picture(upload)
    end

    def self.update_display_name(account, name)
      new(account).update_display_name(name)
    end

    def self.update_username(account, username, force_transfer: false)
      new(account).update_username(username, force_transfer: force_transfer)
    end

    def self.delete_username(account)
      new(account).delete_username
    end

    def self.apply_oba(account, attributes)
      new(account).apply_oba(attributes)
    end

    def initialize(account)
      @account = account
      @client = Meta::Client.new(account)
      @profile = WhatsappProfile.ensure_for(account)
    end

    def update_field(field, value)
      field = field.to_s
      return fail_with("That field cannot be edited here.") unless WhatsappProfile::PROFILE_FIELDS.include?(field)

      attributes = normalize_field(field, value)
      return attributes if attributes.is_a?(Result)

      @client.update_business_profile(attributes)
      @profile.update!(attributes)
      succeed("Saved.")
    rescue Meta::Client::Error => error
      meta_fail(error)
    end

    def update_picture(upload)
      return fail_with("Choose a JPEG or PNG picture.") if upload.blank?

      content_type = upload.content_type.to_s
      return fail_with("The profile picture must be a JPEG or PNG.") unless WhatsappProfile::PICTURE_TYPES.include?(content_type)
      return fail_with("The profile picture must be 5MB or smaller.") if upload.size.to_i > WhatsappProfile::PICTURE_MAX_BYTES

      data = upload.read
      handle = @client.upload_profile_picture(data: data, content_type: content_type, filename: upload.original_filename.to_s.presence || "profile.jpg")
      @client.update_business_profile(profile_picture_handle: handle)
      @profile.profile_picture.attach(io: StringIO.new(data), filename: upload.original_filename.presence || "profile.jpg", content_type: content_type)
      succeed("Profile picture saved.")
    rescue Meta::Client::Error => error
      meta_fail(error)
    end

    def update_display_name(name)
      name = name.to_s.strip
      return fail_with("Enter a display name.") if name.blank?
      return fail_with("Display names can be at most 75 characters.") if name.length > 75
      if @profile.official?
        return fail_with("This number is an Official Business Account. Ask Meta support to change the display name.")
      end

      @client.update_display_name(name)
      @profile.update!(new_display_name: name, new_name_status: "PENDING_REVIEW", name_rejection_reason: nil)
      schedule_demo_name_review if @client.demo?
      succeed("Display name submitted. Meta reviews it before customers see the change.")
    rescue Meta::Client::Error => error
      meta_fail(error)
    end

    def update_username(username, force_transfer: false)
      username = username.to_s.strip
      problems = UsernameRules.errors(username)
      return fail_with("Username #{problems.to_sentence}.") if problems.any?

      if @client.demo?
        return demo_username(username, force_transfer: force_transfer)
      end

      result = @client.update_username(username, transfer_action: (force_transfer ? "force_transfer" : nil))
      @profile.update!(username: username, username_status: result["status"].presence || "approved", username_context: nil)
      succeed("Username saved.")
    rescue Meta::Client::UsernameChangeLimitError => error
      fail_with(UsernameErrors.message_for(error))
    rescue Meta::Client::Error => error
      if UsernameErrors.transfer_required?(error) && !force_transfer
        return Result.new(ok: false, profile: @profile, message: UsernameErrors.message_for(error), transfer_required: true)
      end

      meta_fail(error, UsernameErrors.message_for(error))
    end

    def delete_username
      @client.delete_username
      @profile.update!(username: nil, username_status: nil, username_context: nil)
      succeed("Username removed.")
    rescue Meta::Client::Error => error
      meta_fail(error, UsernameErrors.message_for(error))
    end

    def apply_oba(attributes)
      website = attributes[:business_website_url].to_s.strip
      country = attributes[:primary_country_of_operation].to_s.strip
      return fail_with("Enter the official business website.") if website.blank? || !website.match?(WEBSITE)
      return fail_with("Enter the primary country of operation.") if country.blank?

      links = Array(attributes[:supporting_links]).map { |link| link.to_s.strip }.reject(&:blank?)
      return fail_with("Add between 5 and 10 supporting links.") unless links.size.between?(5, 10)
      return fail_with("Each supporting link must start with http:// or https://.") unless links.all? { |link| link.match?(WEBSITE) }

      payload = {
        business_website_url: website,
        primary_country_of_operation: country,
        primary_language: attributes[:primary_language].to_s.strip.presence,
        parent_business_or_brand: attributes[:parent_business_or_brand].to_s.strip.presence,
        supporting_links: links,
        additional_supporting_information: attributes[:additional_supporting_information].to_s.strip.presence
      }.compact

      result = @client.apply_official_business_account(payload)
      status = result.dig("updated_status", "oba_status").presence || "PENDING"
      message = result.dig("updated_status", "status_message").presence || result["message"].presence || "Application submitted."
      @profile.update!(oba_status: status, oba_status_message: message)
      succeed("Official Business Account application submitted.")
    rescue Meta::Client::Error => error
      meta_fail(error)
    end

    private

    def normalize_field(field, value)
      case field
      when "about"
        text = value.to_s.strip
        return fail_with("About cannot be empty.") if text.blank?
        return fail_with("About must be 1 to 139 characters.") unless text.length.between?(1, 139)

        { about: text }
      when "address"
        text = value.to_s.strip
        return fail_with("Address must be 256 characters or fewer.") if text.length > 256

        { address: text }
      when "description"
        text = value.to_s.strip
        return fail_with("Description must be 512 characters or fewer.") if text.length > 512

        { description: text }
      when "email"
        text = value.to_s.strip
        return fail_with("Email must be 128 characters or fewer.") if text.length > 128
        return fail_with("Enter a valid email address.") if text.present? && !text.match?(EMAIL)

        { email: text }
      when "websites"
        sites = Array(value).map { |site| site.to_s.strip }.reject(&:blank?)
        return fail_with("Add at most two websites.") if sites.size > 2
        return fail_with("Each website must be 256 characters or fewer.") if sites.any? { |site| site.length > 256 }
        return fail_with("Each website must start with http:// or https://.") unless sites.all? { |site| site.match?(WEBSITE) }

        { websites: sites }
      when "vertical"
        code = value.to_s.strip
        return fail_with("Choose a category from the list.") if code.present? && !WhatsappProfile::VERTICALS.key?(code)

        { vertical: code.presence }
      end
    end

    def demo_username(username, force_transfer:)
      if username.downcase == "taken.shop" && !force_transfer
        return Result.new(ok: false, profile: @profile, message: UsernameErrors::MESSAGES["147005"], transfer_required: true)
      end
      if username.downcase == "unavailable"
        return fail_with(UsernameErrors::MESSAGES["147001"])
      end

      status = username.downcase.start_with?("reserve.") ? "reserved" : "approved"
      @profile.update!(username: username, username_status: status, username_context: nil)
      succeed(status == "reserved" ? "Username reserved. Customers will see it once WhatsApp turns usernames on." : "Username saved.")
    end

    def schedule_demo_name_review
      SimulateDisplayNameReviewJob.set(wait: 3.seconds).perform_later(@profile.id)
    rescue StandardError => error
      Rails.logger.error("Demo display name review could not be queued (#{error.class}: #{error.message}); reviewing now")
      SimulateDisplayNameReviewJob.perform_now(@profile.id)
    end

    def succeed(message)
      Result.new(ok: true, profile: @profile.reload, message: message, transfer_required: false)
    end

    def fail_with(message)
      Result.new(ok: false, profile: @profile, message: message, transfer_required: false)
    end

    def meta_fail(error, message = nil)
      @account.update!(reconnect_required: true) if error.token_problem?
      text = message.presence || error.display_message
      text = "#{text}. Meta rejected the saved access token. Reconnect under WhatsApp." if error.token_problem?
      fail_with(text)
    end
  end
end
