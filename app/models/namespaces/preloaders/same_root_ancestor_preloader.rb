# frozen_string_literal: true

module Namespaces
  module Preloaders
    # This class can be used only if all groups have the same top-level
    # group
    class SameRootAncestorPreloader
      def initialize(groups)
        @groups = groups
      end

      def execute
        return @groups if @groups.size < 2

        root = @groups.first.root_ancestor
        @groups.drop(1).each { |group| group.root_ancestor = root }
      end
    end
  end
end
