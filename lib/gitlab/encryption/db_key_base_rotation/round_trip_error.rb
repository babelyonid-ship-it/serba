# frozen_string_literal: true

module Gitlab
  module Encryption
    module DbKeyBaseRotation
      # The re-encrypted value or file doesn't read back as the original. The stored one is left as it was,
      # on an older key.
      RoundTripError = Class.new(StandardError)
    end
  end
end
