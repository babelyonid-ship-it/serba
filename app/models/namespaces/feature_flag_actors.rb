# frozen_string_literal: true

module Namespaces
  class FeatureFlagActors
    def initialize(namespace)
      @namespace = namespace
    end

    def enabled?(feature_flag, type: :development)
      actors = [namespace.root_ancestor]
      actors << namespace if namespace.root_ancestor != namespace

      actors.any? do |actor|
        # rubocop:disable Gitlab/FeatureFlagKeyDynamic -- callers pass literal flag names, so usages stay searchable
        ::Feature.enabled?(feature_flag, actor, type: type)
        # rubocop:enable Gitlab/FeatureFlagKeyDynamic
      end
    end

    private

    attr_reader :namespace
  end
end
