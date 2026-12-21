# frozen_string_literal: true

module Organizations
  class ProjectsFinder < ProjectsFinder
    private

    def by_organization(items)
      return super unless params[:organization] && params[:include_linked_group]

      items.in_organization_or_linked_group(params[:organization])
    end
  end
end
