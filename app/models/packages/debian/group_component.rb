# frozen_string_literal: true

module Packages
  module Debian
    class GroupComponent < ApplicationRecord
      # Must stay above the concern include: its `included` block calls `container_type`.
      class << self
        def container_type
          :group
        end
      end

      include Packages::Debian::Component
    end
  end
end
