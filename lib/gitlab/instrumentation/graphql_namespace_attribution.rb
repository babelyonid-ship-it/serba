# frozen_string_literal: true

module Gitlab
  module Instrumentation
    module GraphqlNamespaceAttribution
      KEY = :graphql_namespace_attribution

      class << self
        def store(attribution)
          ::Gitlab::SafeRequestStore[KEY] = attribution
        end

        def payload
          attribution = ::Gitlab::SafeRequestStore[KEY]
          return {} unless attribution

          { KEY => attribution }
        end
      end
    end
  end
end
