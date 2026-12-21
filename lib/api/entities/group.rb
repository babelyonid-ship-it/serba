# frozen_string_literal: true

module API
  module Entities
    class Group < BasicGroupDetails
      expose :path, documentation: { type: 'String' }
      expose :description, documentation: { type: 'String' }
      expose :visibility, documentation: { type: 'String' }
      expose :share_with_group_lock, documentation: { type: 'Boolean' }
      expose :require_two_factor_authentication,
        documentation: {
          type: 'Boolean',
          desc: "If `true`, the group's own setting requires all users to set up two-factor authentication."
        }
      expose :two_factor_grace_period, documentation: { type: 'Integer' }
      expose :project_creation_level_str, as: :project_creation_level, documentation: { type: 'String' }
      expose :auto_devops_enabled, documentation: { type: 'Boolean', nullable: true }
      expose :subgroup_creation_level_str, as: :subgroup_creation_level, documentation: { type: 'String' }
      expose(:emails_disabled, documentation: { type: 'Boolean' }) { |group, _options| group.emails_disabled? }
      expose :emails_enabled, documentation: { type: 'Boolean' }
      expose(:show_diff_preview_in_email, documentation: { type: 'Boolean' }) do |group, _options|
        group.show_diff_preview_in_email?
      end
      expose :mentions_disabled, documentation: { type: 'Boolean', nullable: true }
      expose :lfs_enabled?, as: :lfs_enabled, documentation: { type: 'Boolean' }
      expose(:archived, documentation: { type: 'Boolean' }) { |group, _options| group.self_or_ancestors_archived? }
      expose :math_rendering_limits_enabled, documentation: { type: 'Boolean' }
      expose :lock_math_rendering_limits_enabled, documentation: { type: 'Boolean' }
      expose(:crm_enabled, documentation: { type: 'Boolean' }) { |group, _options| group.crm_enabled? }
      expose :resource_access_token_notify_inherited, documentation: { type: 'Boolean' }
      expose :lock_resource_access_token_notify_inherited, documentation: { type: 'Boolean' }
      expose :default_branch_name, as: :default_branch, documentation: { type: 'String' }
      expose :default_branch_protection, documentation: { type: 'Integer' }
      expose :default_branch_protection_settings, as: :default_branch_protection_defaults,
        documentation: { type: 'Hash' }
      expose :avatar_url, documentation: { type: 'String' } do |group, _options|
        group.avatar_url(only_path: false)
      end
      expose :request_access_enabled, documentation: { type: 'Boolean' }
      expose :full_name, documentation: { type: 'String' }
      expose :full_path, documentation: { type: 'String' }
      expose :created_at, documentation: { type: 'DateTime' }
      expose :parent_id, documentation: { type: 'Integer', format: 'int64', nullable: true }
      expose :organization_id, documentation: { type: 'Integer', format: 'int64' }
      expose :shared_runners_setting, documentation: { type: 'String' }
      expose :max_artifacts_size, documentation: { type: 'Integer' }

      expose :custom_attributes, using: ::API::Entities::CustomAttribute, if: :with_custom_attributes, documentation: { is_array: true }

      expose :statistics, if: :statistics, documentation: { type: 'Hash' } do
        with_options format_with: ->(value) { value.to_i } do
          expose :storage_size, documentation: { type: 'Integer' }
          expose :repository_size, documentation: { type: 'Integer' }
          expose :wiki_size, documentation: { type: 'Integer' }
          expose :lfs_objects_size, documentation: { type: 'Integer' }
          expose :build_artifacts_size, as: :job_artifacts_size, documentation: { type: 'Integer' }
          expose :pipeline_artifacts_size, documentation: { type: 'Integer' }
          expose :packages_size, documentation: { type: 'Integer' }
          expose :snippets_size, documentation: { type: 'Integer' }
          expose :uploads_size, documentation: { type: 'Integer' }
        end
      end

      # It is always enabled since 18.0
      expose(:marked_for_deletion_on, documentation: { type: 'Date' }) do |group, _options|
        group.self_deletion_scheduled_deletion_created_on&.to_date
      end

      expose :root_storage_statistics, using: ::API::Entities::Namespace::RootStorageStatistics,
        documentation: {
          type: '::API::Entities::Namespace::RootStorageStatistics',
          desc: 'Storage statistics for a top-level group. Returned only when `statistics` is `true` and the ' \
            'user is an administrator. ' \
            '[Introduced](https://gitlab.com/gitlab-org/gitlab/-/issues/469254) in GitLab 17.4.'
        },
        if: ->(group, opts) {
              expose_root_storage_statistics?(group, opts)
            }

      def expose_root_storage_statistics?(group, opts)
        opts[:statistics] && group.root?
      end
    end
  end
end

API::Entities::Group.prepend_mod_with('API::Entities::Group', with_descendants: true)
