# frozen_string_literal: true

module Security
  module TokenStatus
    UNKNOWN = 0
    ACTIVE = 1
    INACTIVE = 2

    STATUSES = {
      unknown: UNKNOWN,
      active: ACTIVE,
      inactive: INACTIVE
    }.freeze

    # Maps a TokenLookupService#find result to a STATUSES key. Tokens without
    # active? (e.g. GroupScimAuthAccessToken) are assumed active.
    # @note Ci::Runner#active? is the pause flag, and a paused runner still authenticates.
    def self.for(token)
      return 'unknown' unless token
      return token.token_expired? ? 'inactive' : 'active' if token.is_a?(::Ci::Runner)
      return 'active' unless token.respond_to?(:active?)

      token.active? ? 'active' : 'inactive'
    end
  end
end
