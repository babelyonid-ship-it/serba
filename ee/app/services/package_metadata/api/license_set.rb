# frozen_string_literal: true

module PackageMetadata
  module API
    # The licenses PMDB holds for one package version: SPDX expressions when it has any,
    # otherwise SPDX identifiers.
    #
    # @!attribute spdx_identifiers [Array<String, nil>]
    # @!attribute spdx_expressions [Array<String>]
    class LicenseSet < Data.define(:spdx_identifiers, :spdx_expressions); end
  end
end
