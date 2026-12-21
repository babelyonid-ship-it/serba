# frozen_string_literal: true

module Packages
  module Debian
    class ProjectComponent < ApplicationRecord
      # Must stay above the concern include: its `included` block calls `container_type`.
      class << self
        def container_type
          :project
        end
      end

      include Packages::Debian::Component
    end
  end
end
