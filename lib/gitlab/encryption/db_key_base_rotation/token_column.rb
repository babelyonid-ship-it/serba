# frozen_string_literal: true

module Gitlab
  module Encryption
    module DbKeyBaseRotation
      # An encrypted token field (`add_authentication_token_field ..., encrypted:`), re-encrypted
      # from its stored `<field>_encrypted` column.
      class TokenColumn
        # @param token_field [Symbol] the token field, for example `:runners_token`
        def initialize(token_field)
          @column = "#{token_field}_encrypted"
        end

        # @return [Array<String>] the stored column
        def columns
          [column]
        end

        # @return [Hash] the options that must match for two declarations to share a column
        def definition
          { column: column }
        end

        # @note Returns nil when the token is empty or already on the current key.
        # @raise [UndecryptableError] when no key decrypts the token, or it decrypts to an empty one
        # @raise [RoundTripError] when the new value doesn't decrypt to the same token
        def reencrypt(values)
          stored = values[column]
          return if stored.blank?

          token = decrypt(stored)
          raise UndecryptableError, "#{column} decrypts to an empty token" if token.blank?
          return if current?(stored, token)

          new_value = Authn::TokenField::EncryptionHelper.encrypt_token(token)
          verify!(new_value, token)

          { column => new_value }
        end

        private

        attr_reader :column

        # @note GCM authenticates the token and nothing deserializes it, so any error means no key decrypts it,
        #   including a malformed value, such as one shorter than the auth tag.
        def decrypt(stored)
          Authn::TokenField::EncryptionHelper.decrypt_token(stored)
        rescue StandardError
          raise UndecryptableError, "#{column} doesn't decrypt with any key"
        end

        # Tokens are encrypted deterministically, so a value on the current key is one of the
        # values the current key gives: the dynamic-nonce format or the legacy static IV.
        def current?(stored, token)
          stored == Authn::TokenField::EncryptionHelper.encrypt_token(token) ||
            stored == Gitlab::CryptoHelper.aes256_gcm_encrypt(token)
        end

        def verify!(new_value, token)
          return if Authn::TokenField::EncryptionHelper.decrypt_token(new_value) == token

          raise RoundTripError, "#{column} doesn't decrypt after re-encryption"
        end
      end
    end
  end
end
