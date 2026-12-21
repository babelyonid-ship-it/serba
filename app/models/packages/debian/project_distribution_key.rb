# frozen_string_literal: true

module Packages
  module Debian
    class ProjectDistributionKey < ApplicationRecord
      # Must stay above the concern include: its `included` block calls `container_type`.
      class << self
        def container_type
          :project
        end
      end

      include Packages::Debian::DistributionKey
    end
  end
end
