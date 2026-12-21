# frozen_string_literal: true

module Projects
  module LookAheadPreloads
    extend ActiveSupport::Concern

    prepended do
      include ::LooksAhead
    end

    private

    def preloads
      {
        namespace: [:namespace],
        %i[namespace full_name] => [{ namespace: :route }],
        %i[namespace full_path] => [{ namespace: :route }],
        archived: { namespace: [:namespace_settings_with_ancestors_inherited_settings] },
        languages: [:repository_languages],
        repository: [:project_feature],
        group: group_details_preloads,
        forked_from: { forked_from_project: [:route, :project_feature, :project_namespace,
          { namespace: :namespace_settings }, :group] },
        open_issues_count: [:project_feature],
        user_permissions: [:project_feature],
        branch_rules: [:project_feature, :route, { namespace: :route }],
        full_path: [:route],
        topics: [:topics],
        import_status: [:import_state],
        service_desk_address: [:project_feature, :service_desk_setting],
        jira_import_status: [:jira_imports],
        container_repositories: [:container_repositories],
        web_path: { namespace: [:route] },
        web_url: { namespace: [:route] },
        is_catalog_resource: [:catalog_resource],
        open_merge_requests_count: [:project_feature]
      }
    end

    # @note `ProjectsResolver` points `project.group` at the loaded namespace, so the group's details are read
    #   from the namespace there. Other resolvers read them from the separately loaded group.
    def group_details_preloads
      details = [:route, :namespace_details]

      self.class.try(:group_shares_namespace?) ? { namespace: details } : { group: details }
    end

    def unconditional_includes
      super.concat([
        :organization,
        :group
      ])
    end
  end
end

Projects::LookAheadPreloads.prepend_mod
