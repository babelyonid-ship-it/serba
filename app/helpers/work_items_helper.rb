# frozen_string_literal: true

module WorkItemsHelper
  include IssuesHelper

  # Minimal data for GraphQL-enabled views, returns only server-provided properties not yet migrated to GraphQL.
  # This method will be removed once all properties are migrated to GraphQL.
  # overridden in EE
  def work_item_views_only_data(resource_parent)
    base_data_legacy_only(resource_parent)
  end

  # overridden in EE
  def add_work_item_show_breadcrumb(resource_parent, _iid)
    path = resource_parent.is_a?(Group) ? issues_group_path(resource_parent) : project_issues_path(resource_parent)

    add_to_breadcrumbs(_('Issues'), path)
  end

  def work_item_path(work_item, **options)
    Gitlab::UrlBuilder.build(work_item, only_path: true, **options)
  end

  def work_item_reference(work_item)
    work_item.to_reference(full: true)
  end

  private

  def base_data_legacy_only(resource_parent)
    {
      full_path: resource_parent.full_path,
      default_branch: resource_parent.is_a?(Project) ? resource_parent.default_branch_or_main : nil,
      router_path: router_path_for(resource_parent)
    }
  end

  def router_path_for(resource_parent)
    resource_parent.is_a?(Group) ? group_work_items_path(resource_parent) : project_work_items_path(resource_parent)
  end
end
