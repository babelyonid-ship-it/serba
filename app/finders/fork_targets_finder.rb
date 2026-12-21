# frozen_string_literal: true

class ForkTargetsFinder
  include Gitlab::Utils::StrongMemoize

  def initialize(project, user)
    @project = project
    @user = user
  end

  def execute(options = {})
    items = fork_targets(options)

    by_search(items, options)
  end

  private

  attr_reader :project, :user

  def by_search(items, options)
    return items if options[:search].blank?

    # Ideally, we should use `items.search(options[:search], include_parents: true)` option
    # But the resulted query has a terrible performance. See issue: https://gitlab.com/gitlab-org/gitlab/-/issues/437731.
    #
    # As a workaround, we can fetch the group's name from the path and search by it.
    search = options[:search].to_s.split('/').last

    items.search(search)
  end

  def fork_targets(options)
    if options[:only_groups]
      groups_accepting_project_creations
    else
      forkable_namespaces.sort_by_type
    end
  end

  def forkable_namespaces
    personal_namespace = Namespace.id_in(user.namespace_id)

    Namespace.from_union([groups_accepting_project_creations, personal_namespace])
  end
  strong_memoize_attr :forkable_namespaces

  def groups_accepting_project_creations
    Groups::AcceptingProjectCreationsFinder.new(user).execute # rubocop: disable CodeReuse/Finder -- fork targets are built from the groups this finder returns
  end
end

ForkTargetsFinder.prepend_mod_with('ForkTargetsFinder')
