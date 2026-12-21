# frozen_string_literal: true

module Packages
  module Debian
    class ProjectComponentFile < ApplicationRecord
      # Must stay above the concern include: its `included` block calls `container_type`.
      class << self
        def container_type
          :project
        end
      end

      include Packages::Debian::ComponentFile
    end
  end
end

Packages::Debian::ProjectComponentFile.prepend_mod
