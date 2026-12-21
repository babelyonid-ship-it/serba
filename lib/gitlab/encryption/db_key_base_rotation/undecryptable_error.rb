# frozen_string_literal: true

module Gitlab
  module Encryption
    module DbKeyBaseRotation
      # There's nothing to rotate: no older key decrypts the stored value, or it decrypts to nothing. Any other error
      # a column raises may leave the value on an older key.
      UndecryptableError = Class.new(StandardError)
    end
  end
end
