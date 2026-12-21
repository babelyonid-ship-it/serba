# frozen_string_literal: true

module DuoChatPanel
  module MfeData
    private

    def mfe_data
      # Without a dev server origin the panel loads the copy bundled from @gitlab-mfe/duo-chat.
      mfe_server_origin = ENV['MFE_SERVER_ORIGIN'].presence if Rails.env.development?

      {
        mfe_local_mode: mfe_server_origin.nil?.to_s,
        mfe_server_origin: mfe_server_origin
      }
    end
  end
end
