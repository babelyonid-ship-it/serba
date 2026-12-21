# frozen_string_literal: true

module MobilePushHelpers
  # @note Mirrors the app's notification extension: AES-256-GCM over
  #   nonce || ciphertext || tag with the version-2 additional data.
  def open_envelope(envelope, key:, device_token:)
    combined = Base64.strict_decode64(envelope[:ciphertext])
    cipher = OpenSSL::Cipher.new('aes-256-gcm').decrypt
    cipher.key = key
    cipher.iv = combined[0, 12]
    cipher.auth_tag = combined[-16..]
    cipher.auth_data = Gitlab::MobilePush::EncryptedContent.additional_data(
      device_token: device_token, issued_at: envelope[:iat]
    )
    plaintext = cipher.update(combined[12...-16]) + cipher.final # rubocop:disable Rails/SaveBang -- OpenSSL::Cipher#update, not an ActiveRecord save
    Gitlab::Json::SafeParser.parse(plaintext)
  end
end
