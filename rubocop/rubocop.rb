# rubocop:disable Naming/FileName
# frozen_string_literal: true

# Load ActiveSupport to ensure that core extensions like `Enumerable#exclude?`
# are available in cop rules like `Performance/CollectionLiteralInLoop`.
require 'active_support/all'

require_relative 'domain_paths'

# Auto-require all cops under `rubocop/cop/**/*.rb`
Dir[File.join(__dir__, 'cop', '**', '*.rb')].each { |file| require file }

# Keeps a `.rubocop_todo` edit from invalidating every cache entry. The env var
# is a kill switch in case the patch ever serves a stale result in CI.
require_relative 'result_cache_patch' unless ENV['RUBOCOP_SKIP_CACHE_PATCH'] == '1'

# rubocop:enable Naming/FileName
