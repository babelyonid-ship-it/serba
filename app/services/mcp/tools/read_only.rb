# frozen_string_literal: true

module Mcp
  module Tools
    module ReadOnly
      def self.permitted?(tool)
        tool.annotations[:readOnlyHint] == true && tool.annotations[:destructiveHint] != true
      end
    end
  end
end
