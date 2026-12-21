# frozen_string_literal: true

module Mutations
  module VirtualRegistries
    module Container
      module Cache
        module Entry
          class Destroy < ::Mutations::VirtualRegistries::Cache::Entry::Destroy
            graphql_name 'ContainerCacheEntryDelete'

            authorize_granular_token permissions: :delete_container_virtual_registry_upstream_cache_entry,
              boundary_type: :group, per_target: true

            field :cache_entry,
              ::Types::VirtualRegistries::Container::Cache::EntryType,
              null: true,
              description: 'Deleted container cache entry.'

            private

            def cache_entry_model
              ::VirtualRegistries::Container::Cache::Remote::Entry
            end

            def available?(entry)
              ::VirtualRegistries::Container.virtual_registry_available?(
                entry.group, current_user, :delete_virtual_registry
              )
            end
          end
        end
      end
    end
  end
end
