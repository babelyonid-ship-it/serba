# frozen_string_literal: true

module Authn
  # The Topology Service refuses an identity claim that breaks these rules, and
  # one refused claim rolls back the whole save. The rules are copied from
  # https://gitlab.com/gitlab-org/cells/topology-service/-/blob/main/internal/services/claim/rules/identity.go
  class IdentityClaimRules
    PROVIDER_FORMAT = /\A[A-Za-z0-9_.-]{1,255}\z/
    # Group SAML extern_uids are only unique per SAML provider.
    PROVIDER_WITHOUT_CLAIMS = 'group_saml'
    EXTERN_UID_FORMAT = /\A[^\x00-\x1F\x7F]+\z/
    EXTERN_UID_MAX_BYTES = 2048

    def initialize(provider:, extern_uid:)
      @provider = provider.to_s
      @extern_uid = extern_uid.to_s
    end

    def accept?
      accepted_provider? && accepted_extern_uid?
    end

    private

    attr_reader :provider, :extern_uid

    def accepted_provider?
      provider.match?(PROVIDER_FORMAT) && !provider.casecmp?(PROVIDER_WITHOUT_CLAIMS)
    end

    def accepted_extern_uid?
      extern_uid.bytesize <= EXTERN_UID_MAX_BYTES && extern_uid.match?(EXTERN_UID_FORMAT)
    end
  end
end
