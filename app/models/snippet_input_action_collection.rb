# frozen_string_literal: true

class SnippetInputActionCollection
  include Gitlab::Utils::StrongMemoize

  attr_reader :actions

  delegate :empty?, :any?, :[], to: :actions

  def initialize(actions = [], allowed_actions: nil)
    @actions = actions.map do |action|
      params = action.merge(allowed_actions: allowed_actions)

      SnippetInputAction.new(**params)
    end
  end

  def to_commit_actions
    actions.map(&:to_commit_action)
  end
  strong_memoize_attr :to_commit_actions

  def valid?
    actions.all?(&:valid?)
  end
  strong_memoize_attr :valid?
end
