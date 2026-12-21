# frozen_string_literal: true

module Gitlab
  module Analytics
    module Aggregation
      module Graphql
        module Mounter
          SIPHON_NOTE = ' Requires Siphon replication to be enabled on the instance.'

          def mount_aggregation_engine(engine, requires_siphon: false, **options, &block)
            options[:field_name] ||= :aggregation
            options[:types_prefix] ||= options[:field_name]

            resolver = Resolvers::Analytics::Aggregation::EngineResolver.build(engine, **options, &block)
            resolver.include(::Analytics::RequiresSiphonReplication) if requires_siphon

            field_options = {
              description: requires_siphon ? "#{options[:description]}#{SIPHON_NOTE}" : options[:description],
              null: true,
              resolver_method: :object,
              authorize: options[:authorize],
              resolver: resolver
            }
            field_options[:experiment] = options[:experiment] if options.key?(:experiment)

            if options[:granular_authorization_opts]
              field_options[:directives] = granular_scope_directive(**options[:granular_authorization_opts])
            end

            field options[:field_name], **field_options
          end
        end
      end
    end
  end
end
