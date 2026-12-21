# frozen_string_literal: true

module EE
  module Gitlab
    module GitalyClient
      module WithFeatureFlagActors
        extend ActiveSupport::Concern
        extend ::Gitlab::Utils::Override
        include ::Gitlab::Utils::StrongMemoize

        override :group_actor
        def group_actor
          if repository_container.is_a?(::GroupWiki)
            ::Feature::Gitaly::ActorWrapper.new(::Group, repository_container.id)
          else
            ::Feature::Gitaly.group_actor(repository_container)
          end
        end
        strong_memoize_attr :group_actor
      end
    end
  end
end
