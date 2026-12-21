# frozen_string_literal: true

# Wikis::PageMetaFinder
#
# Used to filter WikiPage::Meta collections by set of params
#
# Arguments:
#   user - which user to scope visibility for
#   params:
#     search: string - filter by title (ILIKE match)
#     organization_id: integer - keep only wiki pages of projects and groups in this organization
#
module Wikis
  class PageMetaFinder
    def initialize(user, search: nil, organization_id: nil, **)
      @user = user
      @search = search
      @organization_id = organization_id
    end

    def execute
      items = init_collection
      by_search(items)
    end

    # Required by RecentItems#query_items_by_ids to return a typed empty relation
    # when no recent item IDs are found.
    def klass
      WikiPage::Meta
    end

    private

    attr_reader :user, :search, :organization_id

    def init_collection
      project_metas = WikiPage::Meta.active.for_projects_visible_to_user(user)
      group_metas = WikiPage::Meta.active.for_groups_visible_to_user(user)

      if organization_id
        project_metas = project_metas.merge(Project.in_organization(organization_id))
        group_metas = group_metas.merge(Namespace.in_organization(organization_id))
      end

      WikiPage::Meta.from_union([project_metas, group_metas])
    end

    def by_search(items)
      return items unless search.present?

      items.search_by_title(search)
    end
  end
end
