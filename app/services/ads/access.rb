module Ads
  # Who may see ads, and who may spend real money with them.
  module Access
    module_function

    def demo_mode?(project)
      account = project.whatsapp_account
      account.nil? || account.demo_mode?
    end

    # Anyone can sign in with the seeded demo login, so a project it belongs to
    # must never hold a real ad account.
    def public_demo?(project)
      project.users.where(email: User::PUBLIC_DEMO_EMAIL).exists?
    end

    # Why this workspace cannot use a real ad account right now; nil when it can.
    def live_block_reason(project)
      workspace_block_reason(project) ||
        ("Ads are not available for this workspace yet." unless Meta::AppConfig.ads_ready?)
    end

    # The part of that answer that does not depend on the web server's settings,
    # so a background job can check it too.
    def workspace_block_reason(project)
      return "The public demo login cannot connect or run real ads." if public_demo?(project)

      "Connect a live WhatsApp number first. The ad opens a chat with that number." unless project.whatsapp_account&.live?
    end

    # Why an ad cannot be created or published with this connection; nil when it can.
    def run_block_reason(project, connection)
      return "Connect ads first." unless connection&.connected?
      return AdsConnection::CONNECTOR_GONE if connection.connector_gone?
      return "Reconnect ads: Meta no longer accepts the saved access." if connection.needs_reconnect?
      return live_block_reason(project) unless connection.demo?

      "This workspace is live now. Connect a real ad account to run ads." unless demo_mode?(project)
    end

    # Demo leftovers do not count, so a workspace that goes live sees nothing
    # until real ads are set up.
    def visible?(project)
      demo_mode?(project) || Meta::AppConfig.ads_ready? ||
        AdsConnection.exists?(project_id: project.id, demo: false) || Ad.exists?(project_id: project.id, demo: false)
    end
  end
end
