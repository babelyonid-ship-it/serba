# frozen_string_literal: true

class GroupSamlGroupSyncWorker < SystemAccess::BaseSaasGroupSyncWorker
  include ApplicationWorker
  include Gitlab::Utils::StrongMemoize

  data_consistency :sticky, feature_flag: :group_saml_group_sync_workers_load_balancing
  sidekiq_options retry: 3
  feature_category :user_management
  idempotent!
  deduplicate :until_executed, if_deduplicated: :reschedule_once

  loggable_arguments 2

  def perform(user_id, top_level_group_id, group_link_ids)
    @top_level_group = Group.find_by_id(top_level_group_id)
    @group_link_ids = group_link_ids
    @user = User.find_by_id(user_id)

    return unless user && feature_available?(top_level_group) && groups_to_sync?

    sync_and_update_default_membership
  end

  private

  attr_reader :group_link_ids

  def feature_available?(group)
    group && group.saml_group_sync_available?
  end

  def groups_to_sync?
    group_links.any? || group_ids_with_any_links.any?
  end

  def group_links
    links = if skip_subgroup_walk?
              SamlGroupLink.id_in(group_link_ids).in_root_namespace(top_level_group)
            else
              SamlGroupLink.by_id_and_group_id(group_link_ids, group_ids_in_hierarchy)
            end

    links.preload_group
  end
  strong_memoize_attr :group_links

  # @note Only the top-level group and the groups the user is in are checked for links.
  #   Links on other subgroups can't change the sync, so they are not loaded.
  def group_ids_with_any_links
    return super unless skip_subgroup_walk?

    # rubocop: disable CodeReuse/ActiveRecord -- callers need plain ID arrays, same approach as the base worker
    member_group_ids = Member.with_user(user).with_source_type(::Namespace.name).select(:source_id)

    linked_group_ids = SamlGroupLink
      .by_group_id(member_group_ids)
      .in_root_namespace(top_level_group)
      .distinct
      .pluck(:group_id)

    linked_group_ids |= [top_level_group.id] if SamlGroupLink.by_group_id(top_level_group.id).exists?

    linked_group_ids
    # rubocop: enable CodeReuse/ActiveRecord
  end
  strong_memoize_attr :group_ids_with_any_links

  def skip_subgroup_walk?
    Feature.enabled?(:group_saml_group_sync_skip_subgroup_walk, top_level_group)
  end
  strong_memoize_attr :skip_subgroup_walk?
end
