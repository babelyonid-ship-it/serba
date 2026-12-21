# frozen_string_literal: true

module Spec
  module Support
    module Helpers
      module FaviconHelpers
        # @note The overlay draws the icon on a canvas, so only the image it loaded names the icon.
        def expect_favicon(icon)
          wait_for("the #{icon} favicon to load") do
            page.evaluate_script("performance.getEntriesByType('resource').map((entry) => entry.name)")
              .any? { |url| url.include?(icon) }
          end
        end
      end
    end
  end
end
