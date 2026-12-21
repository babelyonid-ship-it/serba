# frozen_string_literal: true

module Packages
  module Debian
    class GenerateDistributionKeyService
      include Gitlab::Utils::StrongMemoize

      NEWLINE_REGEX = /\R/
      INVALID_PASSPHRASE_ERROR = ServiceResponse.error(
        message: 'Passphrase contains invalid characters', reason: :invalid_passphrase
      ).freeze

      def initialize(params: {})
        @params = params
      end

      def execute
        return INVALID_PASSPHRASE_ERROR if invalid_passphrase?

        using_keychain do |ctx|
          # Generate key
          ctx.generate_key generate_key_params

          key = ctx.keys.first # rubocop:disable Gitlab/KeysFirstAndValuesFirst -- ctx.keys is a GPGME method, not a Hash
          fingerprint = key.fingerprint

          # Export private key
          data = GPGME::Data.new
          ctx.export_keys fingerprint, data, GPGME::EXPORT_MODE_SECRET
          data.seek 0
          private_key = data.read

          # Export public key
          data = GPGME::Data.new
          ctx.export_keys fingerprint, data
          data.seek 0
          public_key = data.read

          ServiceResponse.success(
            payload: {
              private_key: private_key,
              public_key: public_key,
              passphrase: passphrase,
              fingerprint: fingerprint
            }
          )
        end
      end

      private

      attr_reader :params

      def passphrase
        params[:passphrase] || ::User.random_password
      end
      strong_memoize_attr :passphrase

      def using_keychain
        Gitlab::Gpg.using_tmp_keychain do
          GPGME::Ctx.new(
            armor: true,
            offline: true,
            pinentry_mode: GPGME::PINENTRY_MODE_LOOPBACK,
            password: passphrase
          ) do |ctx|
            yield ctx
          end
        end
      end

      def generate_key_params
        # https://www.gnupg.org/documentation/manuals/gnupg/Unattended-GPG-key-generation.html
        '<GnupgKeyParms format="internal">' + "\n" +
          {
            'Key-Type': params[:key_type] || 'RSA',
            'Key-Length': params[:key_length] || 4096,
            'Key-Usage': params[:key_usage] || 'sign',
            'Name-Real': params[:name_real] || 'GitLab Debian repository',
            'Name-Email': params[:name_email] || Gitlab.config.gitlab.email_reply_to,
            'Name-Comment': params[:name_comment] || 'GitLab Debian repository automatic signing key',
            'Expire-Date': params[:expire_date] || 0,
            Passphrase: passphrase
          }.map { |k, v| "#{k}: #{v}\n" }.join +
          '</GnupgKeyParms>'
      end

      def invalid_passphrase?
        params[:passphrase]&.match?(NEWLINE_REGEX)
      end
    end
  end
end
