# frozen_string_literal: true

module Authn
  # RFC 8414 appends the issuer's path, the relative URL root, after the well-known segment.
  class OauthIssuerPathConstraint
    def matches?(request)
      request.path_parameters[:issuer_path] == Gitlab.config.gitlab.relative_url_root.chomp('/').delete_prefix('/')
    end
  end
end
