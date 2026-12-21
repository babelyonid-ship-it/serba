# frozen_string_literal: true

module Ai
  module Catalog
    module ItemConsumers
      # Adds the service accounts of the inheritance consumers on each project's top-level group
      # to that project, where the project's settings allow the item.
      class AddInheritedServiceAccountsService
        def initialize(projects:, current_user:)
          @projects = projects.to_a
          @current_user = current_user
        end

        def execute
          memberships = consumers_by_root_id.flat_map do |root_id, consumers|
            consumers.flat_map { |consumer| memberships_for(consumer, projects_by_root_id[root_id]) }
          end

          ::Ai::ServiceAccountProjectMemberBulkAddService.new(memberships, current_user: current_user).execute
        end

        private

        attr_reader :projects, :current_user

        def root_ids_by_project_id
          @root_ids_by_project_id ||= ::Namespaces::ProjectLookup.root_namespace_ids_by_project_ids(projects.map(&:id))
        end

        def memberships_for(consumer, root_projects)
          ::Ai::Catalog::InheritedServiceAccountProjects.new(consumer).allowed(root_projects).map do |project|
            { project: project, service_account: consumer.service_account }
          end
        end

        def projects_by_root_id
          @projects_by_root_id ||= projects.group_by { |project| root_ids_by_project_id[project.id] }
        end

        def consumers_by_root_id
          ::Ai::Catalog::ItemConsumer
            .inherited_with_service_account_for(enabled_root_ids)
            .with_service_account
            .with_items
            .with_group
            .group_by(&:group_id)
        end

        def enabled_root_ids
          root_ids_by_project_id.values.uniq.select do |root_id|
            ::Feature.enabled?(:ai_catalog_group_inherited_consumers, ::Group.actor_from_id(root_id))
          end
        end
      end
    end
  end
end
