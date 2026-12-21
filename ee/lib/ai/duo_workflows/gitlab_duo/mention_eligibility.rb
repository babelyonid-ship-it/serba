# frozen_string_literal: true

module Ai
  module DuoWorkflows
    module GitlabDuo
      # Where GitLab Duo answers a mention in an issue comment.
      module MentionEligibility
        BASE_TYPES = %w[issue task].freeze

        def self.supported_item?(issue)
          issue.project.present? && BASE_TYPES.include?(issue.work_item_type.base_type.to_s)
        end

        def self.flow_available?(issue)
          ::Ai::Catalog::FoundationalFlow.gitlab_duo_v1.available_for?(issue.project.root_ancestor)
        end
      end
    end
  end
end
