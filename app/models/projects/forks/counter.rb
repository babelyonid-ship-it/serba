# frozen_string_literal: true

module Projects
  module Forks
    class Counter
      def initialize(project)
        @project = project
      end

      # @note Returns a lazy value. Build one for each project in a list before reading any of them,
      #   so the counts load in one batch.
      def count
        BatchLoader.for(project).batch do |projects, loader|
          # rubocop: disable CodeReuse/ServiceClass -- cached counts live in this service, as for Project#forks_count
          fork_count_per_project = ::Projects::BatchForksCountService.new(projects).refresh_cache_and_retrieve_data
          # rubocop: enable CodeReuse/ServiceClass

          fork_count_per_project.each do |project, count|
            loader.call(project, count)
          end
        end
      end

      private

      attr_reader :project
    end
  end
end
