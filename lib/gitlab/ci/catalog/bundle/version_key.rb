# frozen_string_literal: true

module Gitlab
  module Ci
    module Catalog
      module Bundle
        # The natural key of a bundled version.
        VersionKey = Struct.new(:server_fqdn, :full_path, :semver)
      end
    end
  end
end
