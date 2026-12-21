# frozen_string_literal: true

module Mcp
  module Tools
    module Concerns
      module GovernedLookups
        ENV_KEY = 'gitlab.mcp.governed_lookups'

        class Store
          def initialize
            @found = {}
          end

          def record(model, identifier, container)
            @found[[model, identifier.to_s]] = container
          end

          def empty?
            @found.empty?
          end

          def recorded?(model, identifier)
            @found.key?([model, identifier.to_s])
          end

          def clear
            @found.clear
          end

          def fetch(model, identifier)
            key = [model, identifier.to_s]
            return @found[key] if @found.key?(key)

            yield
          end
        end

        def governed_lookups
          @governed_lookups ||= Store.new
        end

        def governed_record(model, id)
          governed_lookups.fetch(model, id) { governed_lookups.record(model, id, yield) }
        end

        def expose_governed_lookups(request)
          return if request.nil? || governed_lookups.empty?

          request.env[ENV_KEY] = governed_lookups
        end

        private

        attr_writer :governed_lookups
      end
    end
  end
end
