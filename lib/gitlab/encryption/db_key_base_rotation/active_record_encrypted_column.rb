# frozen_string_literal: true

module Gitlab
  module Encryption
    module DbKeyBaseRotation
      # An Active Record Encryption (`encrypts`) attribute, re-encrypted from its stored ciphertext.
      #
      # The IV, the auth tag and the key reference are in the message header, so the attribute's own
      # column is the only one stored. {TableReencryptor} reads and writes it in
      # `ActiveRecord::Encryption.without_encryption`, so the stored value is the ciphertext as the
      # attribute's cast type reads it: for a `jsonb` column, the parsed message.
      #
      # The decrypted plaintext is the attribute's serialized value, and it's re-encrypted as it is,
      # without a JSON or serializer round trip.
      #
      # {.supported?} accepts an attribute only if all of these are true. The attribute is not deterministic,
      # downcased, or binary. The attribute is not normalized before encryption. Its key provider has fixed keys.
      # Neither its scheme nor its previous schemes set context properties.
      #
      # {#definition} holds the options. Two models must declare these options the same way to share one column.
      class ActiveRecordEncryptedColumn
        # Scheme options that don't change how a value is encrypted. A scheme with any other option, such
        # as `compress: false` or its own `encryptor:`, sets context properties this class doesn't apply.
        SCHEME_OPTIONS = %i[key_provider deterministic downcase ignore_case previous_schemes].freeze

        attr_reader :attribute

        def self.supported?(model, attribute)
          type = attribute_type(model, attribute)
          return false unless type.is_a?(ActiveRecord::Encryption::EncryptedAttributeType)
          return false if type.deterministic? || type.downcase? || type.cast_type.binary?
          # Its normalizer would apply to the ciphertext when it's bound
          return false if normalized?(type.cast_type)
          # An envelope provider's encryption key is a new random key on each call
          return false unless type.scheme.key_provider.is_a?(ActiveRecord::Encryption::KeyProvider)

          [type.scheme, *type.scheme.previous_schemes].all? { |scheme| scheme.to_h.except(*SCHEME_OPTIONS).empty? }
        end

        # @note A `normalizes` declared after `encrypts` wraps the encrypted type. It normalizes the plaintext
        #   when it's assigned, and doesn't apply to a stored value.
        def self.attribute_type(model, attribute)
          type = model.type_for_attribute(attribute)
          normalized?(type) ? type.cast_type : type
        end

        # @note Duck-typed: the `NormalizedValueType` class moved from Active Record to Active Model in Rails 8.1.
        def self.normalized?(type)
          type.respond_to?(:normalizer) && type.respond_to?(:cast_type)
        end

        # @raise [ArgumentError] when the attribute isn't {.supported?}
        def initialize(model, attribute)
          unless self.class.supported?(model, attribute)
            raise ArgumentError, "#{model.name}##{attribute} can't be re-encrypted from its ciphertext"
          end

          @model = model
          @attribute = attribute
          @column = attribute.to_s
          # Not the context's encryptor, which is the `NullEncryptor` in a `without_encryption` block
          @encryptor = ActiveRecord::Encryption::Encryptor.new
        end

        def columns
          [column]
        end

        def definition
          { cast_type: type.cast_type.class.name, scheme: scheme_definition(scheme) }
        end

        # @note Only a decryption with the current key alone tells that a value is on it: a key's ID is
        #   16 bits of its secret's SHA-1, and a value can be written without a key reference.
        # @raise [UndecryptableError] when no key decrypts the value
        # @raise [RoundTripError] when the new value doesn't decrypt to the same bytes
        def reencrypt(values)
          stored = values[column]
          return if stored.blank?

          ciphertext = ciphertext_of(stored)
          return if ciphertext == column_default || current?(ciphertext)

          plaintext = decrypt_with_any_scheme(ciphertext)
          new_value = stored_value_of(encrypt(plaintext))
          verify!(new_value, plaintext)

          { column => new_value }
        end

        private

        attr_reader :model, :column, :encryptor

        def current?(ciphertext)
          decrypt(ciphertext, current_key_provider)
          true
        rescue ActiveRecord::Encryption::Errors::Base
          false
        end

        # @note The `previous:` schemes come after the attribute's scheme, so that a value moves off a
        #   scheme the attribute no longer encrypts with.
        def decrypt_with_any_scheme(ciphertext)
          [scheme, *scheme.previous_schemes].each do |candidate|
            return decrypt(ciphertext, candidate.key_provider)
          rescue ActiveRecord::Encryption::Errors::Base
            next
          end

          raise UndecryptableError, "#{model.name}##{attribute} doesn't decrypt with any key"
        end

        def encrypt(plaintext)
          encryptor.encrypt(plaintext, key_provider: scheme.key_provider, cipher_options: { deterministic: false })
        end

        def decrypt(ciphertext, key_provider)
          encryptor.decrypt(ciphertext, key_provider: key_provider)
        end

        # @note The new value is checked as it will be written, after the cast type's round trip.
        def verify!(new_value, plaintext)
          return if decrypts_to?(new_value, plaintext)

          raise RoundTripError, "#{model.name}##{attribute} doesn't decrypt after re-encryption"
        end

        def decrypts_to?(new_value, plaintext)
          decrypted = decrypt(ciphertext_of(new_value), current_key_provider)
          decrypted.b == plaintext.b && decrypted.encoding == plaintext.encoding
        rescue ActiveRecord::Encryption::Errors::Base
          false
        end

        # @note Without encryption, the attribute type still casts, so a `jsonb` column reads as the
        #   parsed message. Its cast type turns it back into the serialized message.
        def ciphertext_of(stored)
          type.cast_type.serialize(stored)
        end

        def stored_value_of(ciphertext)
          type.cast_type.deserialize(ciphertext)
        end

        # @note Like the attribute type, a value equal to the column default isn't decrypted.
        def column_default
          model.columns_hash.fetch(column).default
        end

        # @note A new key, since a provider tags its encryption key with its ID, and a tag can't be set twice.
        def current_key_provider
          ActiveRecord::Encryption::KeyProvider.new(
            ActiveRecord::Encryption::Key.new(scheme.key_provider.encryption_key.secret))
        end

        # @note The key digests tell apart schemes with keys of their own, such as `key:`, even when their
        #   16-bit key IDs collide. An envelope provider has no fixed keys, so its class is all there is.
        def scheme_definition(scheme)
          {
            key_provider: scheme.key_provider.class.name,
            key_digests: key_digests(scheme.key_provider),
            deterministic: scheme.deterministic?,
            previous_schemes: scheme.previous_schemes.map { |previous| scheme_definition(previous) }
          }
        end

        # @note Only compared, never logged
        def key_digests(key_provider)
          return unless key_provider.is_a?(ActiveRecord::Encryption::KeyProvider)

          key_provider.decryption_keys(ActiveRecord::Encryption::Message.new)
            .map { |key| OpenSSL::Digest::SHA256.hexdigest(key.secret) }
        end

        def scheme
          type.scheme
        end

        def type
          self.class.attribute_type(model, attribute)
        end
      end
    end
  end
end
