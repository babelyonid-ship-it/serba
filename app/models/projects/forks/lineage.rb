# frozen_string_literal: true

module Projects
  module Forks
    class Lineage
      def initialize(project)
        @project = project
      end

      # @note Only the direct parent counts, not projects further up the fork network.
      def forked_from?(other_project)
        project.forked? && project.forked_from_project == other_project
      end

      def fork_source
        return unless project.forked?

        project.forked_from_project || project.fork_network&.root_project
      end

      def same_network_as?(other_project)
        return false if project.fork_network.nil? || other_project.fork_network.nil?

        project.fork_network == other_project.fork_network
      end

      private

      attr_reader :project
    end
  end
end
