# frozen_string_literal: true

module Packages
  module Debian
    class GroupDistribution < ApplicationRecord
      # Must stay above the concern include: its `included` block calls `container_type`.
      class << self
        def container_type
          :group
        end
      end

      include Packages::Debian::Distribution

      def packages
        ::Packages::Debian::Package
          .for_projects(group.all_projects.public_only)
          .with_codename(codename)
      end
    end
  end
end
