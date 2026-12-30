module Profiles
  module UsernameErrors
    MESSAGES = {
      "147001" => "That username is not available. Try another one.",
      "147002" => "This account is not eligible to request a username yet. The business portfolio needs a higher messaging limit.",
      "147003" => "Link this phone number to the Facebook Page that already uses that username, then try again.",
      "147004" => "Link this phone number to the Instagram account that already uses that username, then try again.",
      "147005" => "That username is already on another phone number in this business portfolio. Confirm the transfer to move it here.",
      "147006" => "This number is also used with the WhatsApp Business app. Manage its username from the WhatsApp Business app.",
      "147007" => "This number already has a reserved username. Set that username, or delete it before requesting a different one."
    }.freeze

    module_function

    def message_for(error)
      return "This number has reached the username change limit. Wait until the 14-day window resets, then try again." if error.is_a?(Meta::Client::UsernameChangeLimitError)

      MESSAGES[error.code.to_s].presence || error.display_message
    end

    def transfer_required?(error)
      error.code.to_s == "147005"
    end
  end
end
