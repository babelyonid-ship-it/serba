# frozen_string_literal: true

require 'spec_helper'

# See https://gitlab.com/gitlab-org/gitlab/-/work_items/618695
RSpec.describe API::Settings, 'PUT /application/settings parameter types', feature_category: :api do
  using RSpec::Parameterized::TableSyntax

  ce_documentation_only_types = {
    'allow_account_deletion' => 'Boolean',
    'allow_application_default_credentials_for_offline_transfer' => 'Boolean',
    'allow_bypass_placeholder_confirmation' => 'Boolean',
    'allow_local_requests_from_system_hooks' => 'Boolean',
    'allow_local_requests_from_web_hooks_and_services' => 'Boolean',
    'allow_project_creation_for_guest_and_below' => 'Boolean',
    'allow_s3_compatible_storage_for_offline_transfer' => 'Boolean',
    'archive_builds_in_human_readable' => 'String',
    'asciidoc_max_includes' => 'Integer',
    'authorized_keys_enabled' => 'Boolean',
    'auto_accept_awarded_achievements' => 'Boolean',
    'auto_devops_domain' => 'String',
    'auto_devops_enabled' => 'Boolean',
    'block_jwt_for_reclaimed_paths' => 'Boolean',
    'bulk_import_max_download_file_size' => 'Integer',
    'can_create_group' => 'Boolean',
    'ci_delete_pipelines_in_seconds_limit_human_readable' => 'String',
    'ci_max_total_yaml_size_bytes' => 'Integer',
    'ci_partitions_in_seconds_limit' => 'Integer',
    'ci_partitions_in_seconds_limit_human_readable' => 'String',
    'commit_email_hostname' => 'String',
    'concurrent_relation_export_limit' => 'Integer',
    'container_expiration_policies_enable_historic_entries' => 'Boolean',
    'container_registry_cleanup_tags_service_max_list_size' => 'Integer',
    'container_registry_delete_tags_service_timeout' => 'Integer',
    'container_registry_expiration_policies_caching' => 'Boolean',
    'container_registry_expiration_policies_worker_capacity' => 'Integer',
    'create_organization_api_limit' => 'Integer',
    'custom_http_clone_url_root' => 'String',
    'default_branch_name' => 'String',
    'default_dark_syntax_highlighting_theme' => 'Integer',
    'default_preferred_language' => 'String',
    'default_syntax_highlighting_theme' => 'Integer',
    'delete_inactive_projects' => 'Boolean',
    'deletion_adjourned_period' => 'Integer',
    'diff_max_commits' => 'Integer',
    'diff_max_files' => 'Integer',
    'diff_max_lines' => 'Integer',
    'diff_max_patch_bytes' => 'Integer',
    'diff_max_versions' => 'Integer',
    'disable_password_authentication_for_users_with_sso_identities' => 'Boolean',
    'dns_rebinding_protection_enabled' => 'Boolean',
    'email_restrictions' => 'String',
    'email_restrictions_enabled' => 'Boolean',
    'enforce_terms' => 'Boolean',
    'external_auth_client_cert' => 'String',
    'external_auth_client_key' => 'String',
    'external_auth_client_key_pass' => 'String',
    'external_authorization_service_default_label' => 'String',
    'external_authorization_service_enabled' => 'Boolean',
    'external_authorization_service_timeout' => 'Float',
    'external_authorization_service_url' => 'String',
    'external_pipeline_validation_service_timeout' => 'Integer',
    'external_pipeline_validation_service_token' => 'String',
    'external_pipeline_validation_service_url' => 'String',
    'failed_login_attempts_unlock_period_in_minutes' => 'Integer',
    'first_day_of_week' => 'Integer',
    'github_gists_import_limit' => 'Integer',
    'gitlab_dedicated_instance' => 'Boolean',
    'gitlab_environment_toolkit_instance' => 'Boolean',
    'gitlab_product_usage_data_enabled' => 'Boolean',
    'gitlab_shell_operation_limit' => 'Integer',
    'group_api_limit' => 'Integer',
    'group_archive_unarchive_api_limit' => 'Integer',
    'group_create_limit' => 'Integer',
    'group_hooks_create_limit' => 'Integer',
    'group_download_export_limit' => 'Integer',
    'group_export_limit' => 'Integer',
    'group_import_limit' => 'Integer',
    'group_invited_groups_api_limit' => 'Integer',
    'group_projects_api_limit' => 'Integer',
    'group_shared_groups_api_limit' => 'Integer',
    'groups_api_limit' => 'Integer',
    'hashed_storage_enabled' => 'Boolean',
    'helm_max_packages_count' => 'Integer',
    'hide_third_party_offers' => 'Boolean',
    'import_jobs_concurrency_limit' => 'Integer',
    'inactive_projects_delete_after_months' => 'Integer',
    'inactive_projects_min_size_mb' => 'Integer',
    'inactive_projects_send_warning_email_after_months' => 'Integer',
    'inactive_resource_access_tokens_delete_after_days' => 'Integer',
    'include_optional_metrics_in_service_ping' => 'Boolean',
    'issuable_csv_import_limit' => 'Integer',
    'keep_latest_artifact' => 'Boolean',
    'kroki_diagram_proxy_enabled' => 'Boolean',
    'kroki_formats' => 'Hash',
    'label_delete_limit' => 'Integer',
    'lock_require_sha_for_merge' => 'Boolean',
    'max_http_decompressed_size' => 'Integer',
    'max_http_response_csv_structural_chars' => 'Integer',
    'max_http_response_json_depth' => 'Integer',
    'max_http_response_json_structural_chars' => 'Integer',
    'max_http_response_size_limit' => 'Integer',
    'max_http_response_xml_structural_chars' => 'Integer',
    'max_login_attempts' => 'Integer',
    'max_yaml_depth' => 'Integer',
    'max_yaml_size_bytes' => 'Integer',
    'members_delete_limit' => 'Integer',
    'minimum_password_length' => 'Integer',
    'mirror_available' => 'Boolean',
    'notes_create_limit' => 'Integer',
    'notes_create_limit_allowlist_raw' => 'String',
    'notify_on_unknown_sign_in' => 'Boolean',
    'nuget_skip_metadata_url_validation' => 'Boolean',
    'offline_transfer_exports_enabled' => 'Boolean',
    'offline_transfer_imports_enabled' => 'Boolean',
    'package_registry_allow_anyone_to_pull_option' => 'Boolean',
    'package_registry_cleanup_policies_worker_capacity' => 'Integer',
    'pages_deployments_api_limit' => 'Integer',
    'pages_domain_verification_enabled' => 'Boolean',
    'pages_unique_domain_default_enabled' => 'Boolean',
    'pg_ash_sample_interval_seconds' => 'Integer',
    'pg_ash_sampling_enabled' => 'Boolean',
    'plantuml_diagram_proxy_enabled' => 'Boolean',
    'project_api_limit' => 'Integer',
    'project_create_limit' => 'Integer',
    'project_hooks_create_limit' => 'Integer',
    'project_download_export_limit' => 'Integer',
    'project_export_limit' => 'Integer',
    'project_import_limit' => 'Integer',
    'project_invited_groups_api_limit' => 'Integer',
    'project_members_api_limit' => 'Integer',
    'project_repositories_blame_limit' => 'Integer',
    'project_repositories_blame_unauthenticated_limit' => 'Integer',
    'project_repositories_blobs_batch_limit' => 'Integer',
    'projects_api_limit' => 'Integer',
    'projects_api_rate_limit_unauthenticated' => 'Integer',
    'protected_ci_variables' => 'Boolean',
    'rate_limiting_response_text' => 'String',
    'receive_max_input_size' => 'Integer',
    'relation_export_batch_size' => 'Integer',
    'remember_me_enabled' => 'Boolean',
    'require_admin_two_factor_authentication' => 'Boolean',
    'require_email_verification_on_account_locked' => 'Boolean',
    'require_sha_for_merge' => 'Boolean',
    'runner_jobs_endpoints_api_limit' => 'Integer',
    'runner_jobs_patch_trace_api_limit' => 'Integer',
    'runner_jobs_request_api_limit' => 'Integer',
    'runner_manager_creation_limit' => 'Integer',
    'search_rate_limit' => 'Integer',
    'search_rate_limit_allowlist_raw' => 'String',
    'search_rate_limit_unauthenticated' => 'Integer',
    'sidekiq_job_limiter_compression_threshold_bytes' => 'Integer',
    'sidekiq_job_limiter_limit_bytes' => 'Integer',
    'sidekiq_job_limiter_mode' => 'String',
    'sidekiq_timezone_override' => 'String',
    'sign_in_restrictions' => 'Hash',
    'silent_admin_exports_enabled' => 'Boolean',
    'silent_mode_enabled' => 'Boolean',
    'snippet_size_limit' => 'Integer',
    'snowplow_database_collector_hostname' => 'String',
    'spam_check_api_key' => 'String',
    'static_objects_external_storage_auth_token' => 'String',
    'static_objects_external_storage_url' => 'String',
    'system_hooks_create_limit' => 'Integer',
    'tags_create_limit' => 'Integer',
    'terms' => 'String',
    'throttle_authenticated_api_enabled' => 'Boolean',
    'throttle_authenticated_api_period_in_seconds' => 'Integer',
    'throttle_authenticated_api_requests_per_period' => 'Integer',
    'throttle_authenticated_deprecated_api_enabled' => 'Boolean',
    'throttle_authenticated_deprecated_api_period_in_seconds' => 'Integer',
    'throttle_authenticated_deprecated_api_requests_per_period' => 'Integer',
    'throttle_authenticated_files_api_enabled' => 'Boolean',
    'throttle_authenticated_files_api_period_in_seconds' => 'Integer',
    'throttle_authenticated_files_api_requests_per_period' => 'Integer',
    'throttle_authenticated_git_http_enabled' => 'Boolean',
    'throttle_authenticated_git_http_period_in_seconds' => 'Integer',
    'throttle_authenticated_git_http_requests_per_period' => 'Integer',
    'throttle_authenticated_git_lfs_enabled' => 'Boolean',
    'throttle_authenticated_git_lfs_period_in_seconds' => 'Integer',
    'throttle_authenticated_git_lfs_requests_per_period' => 'Integer',
    'throttle_authenticated_mcp_enabled' => 'Boolean',
    'throttle_authenticated_mcp_period_in_seconds' => 'Integer',
    'throttle_authenticated_mcp_requests_per_period' => 'Integer',
    'throttle_authenticated_dependency_proxy_enabled' => 'Boolean',
    'throttle_authenticated_dependency_proxy_period_in_seconds' => 'Integer',
    'throttle_authenticated_dependency_proxy_requests_per_period' => 'Integer',
    'throttle_authenticated_packages_api_enabled' => 'Boolean',
    'throttle_authenticated_packages_api_period_in_seconds' => 'Integer',
    'throttle_authenticated_packages_api_requests_per_period' => 'Integer',
    'throttle_authenticated_web_enabled' => 'Boolean',
    'throttle_authenticated_web_period_in_seconds' => 'Integer',
    'throttle_authenticated_web_requests_per_period' => 'Integer',
    'throttle_protected_paths_enabled' => 'Boolean',
    'throttle_protected_paths_period_in_seconds' => 'Integer',
    'throttle_protected_paths_requests_per_period' => 'Integer',
    'throttle_unauthenticated_api_enabled' => 'Boolean',
    'throttle_unauthenticated_api_period_in_seconds' => 'Integer',
    'throttle_unauthenticated_api_requests_per_period' => 'Integer',
    'throttle_unauthenticated_deprecated_api_enabled' => 'Boolean',
    'throttle_unauthenticated_deprecated_api_period_in_seconds' => 'Integer',
    'throttle_unauthenticated_deprecated_api_requests_per_period' => 'Integer',
    'throttle_unauthenticated_files_api_enabled' => 'Boolean',
    'throttle_unauthenticated_files_api_period_in_seconds' => 'Integer',
    'throttle_unauthenticated_files_api_requests_per_period' => 'Integer',
    'throttle_unauthenticated_enabled' => 'Boolean',
    'throttle_unauthenticated_git_http_enabled' => 'Boolean',
    'throttle_unauthenticated_git_http_period_in_seconds' => 'Integer',
    'throttle_unauthenticated_git_http_requests_per_period' => 'Integer',
    'throttle_unauthenticated_packages_api_enabled' => 'Boolean',
    'throttle_unauthenticated_packages_api_period_in_seconds' => 'Integer',
    'throttle_unauthenticated_packages_api_requests_per_period' => 'Integer',
    'throttle_unauthenticated_period_in_seconds' => 'Integer',
    'throttle_unauthenticated_requests_per_period' => 'Integer',
    'throttle_unauthenticated_web_enabled' => 'Boolean',
    'throttle_unauthenticated_web_period_in_seconds' => 'Integer',
    'throttle_unauthenticated_web_requests_per_period' => 'Integer',
    'time_tracking_limit_to_hours' => 'Boolean',
    'todos_list_api_limit' => 'Integer',
    'top_level_group_creation_enabled' => 'Boolean',
    'unique_ips_limit_enabled' => 'Boolean',
    'unique_ips_limit_per_user' => 'Integer',
    'unique_ips_limit_time_window' => 'Integer',
    'update_runner_versions_enabled' => 'Boolean',
    'use_clickhouse_for_analytics' => 'Boolean',
    'user_contributed_projects_api_limit' => 'Integer',
    'user_default_external' => 'Boolean',
    'user_default_internal_regex' => 'String',
    'user_defaults_to_private_profile' => 'Boolean',
    'user_oauth_applications' => 'Boolean',
    'user_projects_api_limit' => 'Integer',
    'user_show_add_ssh_key_message' => 'Boolean',
    'user_starred_projects_api_limit' => 'Integer',
    'users_api_limit_followers' => 'Integer',
    'users_api_limit_following' => 'Integer',
    'users_api_limit_gpg_key' => 'Integer',
    'users_api_limit_gpg_keys' => 'Integer',
    'users_api_limit_ssh_key' => 'Integer',
    'users_api_limit_ssh_keys' => 'Integer',
    'users_api_limit_status' => 'Integer',
    'users_get_by_id_limit_allowlist_raw' => 'String',
    'version_check_enabled' => 'Boolean',
    'web_hook_event_resend_limit' => 'Integer',
    'web_hook_test_limit' => 'Integer',
    'wiki_read_request_limit_unauthenticated' => 'Integer',
    'work_item_hierarchy_add_children_limit' => 'Integer'
  }

  ee_documentation_only_types = {
    'allow_all_integrations' => 'Boolean',
    'allow_group_owners_to_manage_ldap' => 'Boolean',
    'allowed_integrations' => '[String]',
    'automatic_purchased_storage_allocation' => 'Boolean',
    'check_namespace_plan' => 'Boolean',
    'delete_unconfirmed_users' => 'Boolean',
    'dependency_firewall_policies_per_configuration_limit' => 'Integer',
    'dependency_scanning_sbom_scan_api_download_limit' => 'Integer',
    'dependency_scanning_sbom_scan_api_upload_limit' => 'Integer',
    'disable_invite_members' => 'Boolean',
    'duo_agent_platform_enabled' => 'Boolean',
    'duo_availability' => 'String',
    'duo_project_memory_enabled' => 'Boolean',
    'duo_token_usage_tracking_enabled' => 'Boolean',
    'duo_workflow_file_attachments_enabled' => 'Boolean',
    'elasticsearch_client_adapter' => 'String',
    'elasticsearch_indexed_field_length_limit' => 'Integer',
    'elasticsearch_indexed_file_size_limit_kb' => 'Integer',
    'elasticsearch_max_bulk_concurrency' => 'Integer',
    'elasticsearch_max_bulk_size_mb' => 'Integer',
    'elasticsearch_max_code_indexing_concurrency' => 'Integer',
    'elasticsearch_replicas' => '[Integer, Hash]',
    'elasticsearch_requeue_workers' => 'Boolean',
    'elasticsearch_retry_on_failure' => 'Integer',
    'elasticsearch_shards' => '[Integer, Hash]',
    'elasticsearch_worker_number_of_shards' => 'Integer',
    'enforce_namespace_storage_limit' => 'Boolean',
    'enforce_pipl_compliance' => 'Boolean',
    'geo_node_allowed_ips' => 'String',
    'geo_status_timeout' => 'Integer',
    'globally_allowed_ips' => 'String',
    'group_secrets_limit' => 'Integer',
    'lock_memberships_to_saml' => 'Boolean',
    'max_personal_access_token_lifetime' => 'Integer',
    'max_ssh_key_lifetime' => 'Integer',
    'mirror_capacity_threshold' => 'Integer',
    'mirror_max_capacity' => 'Integer',
    'mirror_max_delay' => 'Integer',
    'package_metadata_purl_types' => '[Integer]',
    'password_lowercase_required' => 'Boolean',
    'password_number_required' => 'Boolean',
    'password_symbol_required' => 'Boolean',
    'password_uppercase_required' => 'Boolean',
    'pipeline_execution_policies_per_configuration_limit' => 'Integer',
    'project_secrets_limit' => 'Integer',
    'scan_execution_policies_action_limit' => 'Integer',
    'scan_execution_policies_per_configuration_limit' => 'Integer',
    'scan_execution_policies_schedule_limit' => 'Integer',
    'secret_push_protection_available' => 'Boolean',
    'security_approval_policies_limit' => 'Integer',
    'security_mr_report_cache_lifetime_minutes' => 'Integer',
    'shared_runners_minutes' => 'Integer',
    'throttle_incident_management_notification_enabled' => 'Boolean',
    'throttle_incident_management_notification_per_period' => 'Integer',
    'throttle_incident_management_notification_period_in_seconds' => 'Integer',
    'unconfirmed_users_delete_after_days' => 'Integer',
    'vulnerability_management_policies_per_configuration_limit' => 'Integer'
  }

  expected_types =
    Gitlab.ee? ? ce_documentation_only_types.merge(ee_documentation_only_types) : ce_documentation_only_types

  # Remove a setting when you declare it; never add one.
  let(:known_untyped_settings) do
    %w[
      ai_audit_events_streaming_enabled
      allow_contribution_mapping_to_admins
      allow_deploy_tokens_and_keys_with_external_authn
      allow_possible_spam
      allow_top_level_group_owners_to_create_service_accounts
      anonymous_searches_allowed
      auto_duo_code_review_on_push_enabled
      background_operations_max_jobs
      can_create_organization
      ci_cd_catalog_projects_allowlist
      ci_cd_catalog_projects_allowlist_raw
      cross_reference_checks_limit
      cube_api_base_url
      cube_api_key
      deactivate_dormant_users
      deactivate_dormant_users_period
      deactivation_email_additional_text
      default_search_scope
      delay_user_account_self_deletion
      delete_merged_branches_limit
      deny_all_requests_except_allowed
      display_gitlab_credits_user_data
      domain_allowlist_raw
      domain_denylist_raw
      duo_auto_mode_availability
      duo_auto_mode_enabled
      duo_chat_expiration_column
      duo_chat_expiration_days
      duo_cli_enabled
      duo_code_suggestions_availability
      duo_custom_agents_availability
      duo_custom_flows_availability
      duo_external_agents_availability
      duo_foundational_flows_availability
      duo_foundational_flows_enabled
      duo_remote_flows_availability
      duo_scheduled_automations_availability
      duo_workflow_oauth_application_id
      dynamic_client_registration_enabled
      elastic_migration_worker_enabled
      elasticsearch_analyzers_kuromoji_enabled
      elasticsearch_analyzers_kuromoji_search
      elasticsearch_analyzers_smartcn_enabled
      elasticsearch_analyzers_smartcn_search
      elasticsearch_aws_role_arn
      elasticsearch_client_request_timeout
      elasticsearch_code_scope
      elasticsearch_indexing_timeout_minutes
      enable_member_promotion_management
      enabled_expanded_logging
      enforce_ci_inbound_job_token_scope_enabled
      enforce_email_subaddress_restrictions
      enforce_granular_tokens
      epic_move_list_limit
      error_tracking_api_url
      error_tracking_enabled
      fetch_observability_alerts_from_cloud
      force_pages_access_control
      foundational_agents_default_enabled
      foundational_agents_statuses
      global_search_block_anonymous_searches_enabled
      global_search_code_enabled
      global_search_commits_enabled
      global_search_groups_enabled
      global_search_limited_indexing_enabled
      global_search_merge_requests_enabled
      global_search_snippet_titles_enabled
      global_search_users_enabled
      global_search_wiki_enabled
      global_search_work_items_enabled
      glql_db_seconds_per_ip_limit
      glql_db_seconds_per_query_limit
      glql_db_seconds_per_user_limit
      glql_duo_db_seconds_per_user_limit
      granular_tokens_enforced_after
      instance_level_ai_beta_features_enabled
      instance_token_prefix
      invitation_flow_enforcement
      ipv6_rate_limit_prefix_length
      jira_connect_additional_audience_url
      lock_memberships_to_ldap
      lock_model_prompt_cache_enabled
      lock_resource_access_token_notify_inherited
      markdown_upload_limit_megabytes_per_day
      math_rendering_limits_enabled
      max_artifacts_content_include_size
      mcp_server_enabled
      merge_request_diff_download_request_limit
      merge_request_diff_resources_request_limit
      merge_request_diffs_page_request_limit
      merge_requests_update_limit
      milestone_destroy_limit
      model_prompt_cache_enabled
      observability_backend_ssl_verification_enabled
      orbit_auto_index_root_namespace
      orbit_dap_enabled_by_default
      organization_cluster_agent_authorization_enabled
      outbound_local_requests_allowlist_raw
      pages_extra_deployments_default_expiry_seconds
      policy_store_experiment_enabled
      product_analytics_configurator_connection_string
      product_analytics_data_collector_host
      product_analytics_enabled
      project_repositories_archive_limit
      project_repositories_archive_unauthenticated_limit
      project_repositories_compare_limit
      project_repositories_compare_unauthenticated_limit
      project_repository_commits_api_limit
      protected_branch_write_limit
      protected_paths_for_get_request_raw
      protected_paths_raw
      reindexing_minimum_index_size
      reindexing_minimum_relative_bloat_size
      resource_access_token_notify_inherited
      root_moved_permanently_redirection
      secret_detection_service_auth_token
      secret_detection_service_url
      secret_detection_token_revocation_token
      sentry_clientside_dsn
      sentry_clientside_traces_sample_rate
      sentry_dsn
      sentry_enabled
      sentry_environment
      tool_approval_for_session_availability
      tool_approval_for_session_enabled
      track_namespace_visits_limit
      usage_ping_features_enabled
      usage_ping_generation_enabled
      vac_project_ids_raw
      vscode_extension_marketplace_enabled
      vscode_extension_marketplace_extension_host_domain
      vscode_extension_marketplace_single_origin_fallback_enabled
      work_item_move_limit
      work_item_update_limit
      zoekt_auto_index_root_namespace
      zoekt_cache_response
      zoekt_cpu_to_tasks_ratio
      zoekt_default_number_of_replicas
      zoekt_force_reindexing_percentage
      zoekt_indexed_file_size_limit
      zoekt_indexing_enabled
      zoekt_indexing_parallelism
      zoekt_indexing_paused
      zoekt_indexing_timeout
      zoekt_initial_indexing_limit
      zoekt_lost_node_threshold
      zoekt_max_projects_for_legacy_search
      zoekt_max_restarts_15m
      zoekt_maximum_files
      zoekt_rollout_batch_size
      zoekt_rollout_retry_interval
      zoekt_search_enabled
      zoekt_trigram_max
    ]
  end

  let(:route_params) do
    route = described_class.routes.find do |route|
      route.request_method == 'PUT' && route.path.include?('application/settings')
    end

    route.params
  end

  let(:settings) { API::Helpers::SettingsHelpers.optional_attributes.map(&:to_s).uniq }

  let(:untyped_settings) do
    settings.reject do |name|
      options = route_params.fetch(name, {})

      options[:desc] && (options[:type] || options.dig(:documentation, :type))
    end
  end

  it 'declares every setting with a description and a type' do
    new_untyped = untyped_settings - known_untyped_settings

    expect(new_untyped).to be_empty, <<~MESSAGE
      Declare these settings in lib/api/settings.rb or ee/lib/ee/api/helpers/settings_helpers.rb
      with `desc:` and `type:`, and add a row to this spec if the type is documentation only:
      #{new_untyped.join(', ')}
    MESSAGE
  end

  it 'lists only settings that still have no description or type' do
    expect((known_untyped_settings & settings) - untyped_settings).to be_empty
  end

  it 'lists only settings that exist', if: Gitlab.ee? do
    expect(known_untyped_settings - settings).to be_empty
  end

  it 'has a row for every parameter with a documentation-only type' do
    documented = route_params.filter_map do |name, options|
      name if options.dig(:documentation, :type) && !options.key?(:type)
    end

    expect(documented).to match_array(expected_types.keys)
  end

  where(:name, :documented_type) do
    expected_types.to_a
  end

  with_them do
    it 'documents the type without making Grape check it', :aggregate_failures do
      expect(route_params[name]).not_to have_key(:type)
      expect(route_params.dig(name, :documentation, :type)).to eq(documented_type)
    end
  end
end
