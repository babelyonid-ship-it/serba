# frozen_string_literal: true

module Packages
  module Debian
    class ProjectDistribution < ApplicationRecord
      # Must stay above the concern include: its `included` block calls `container_type`.
      class << self
        def container_type
          :project
        end
      end

      include Packages::Debian::Distribution

      has_many :publications, class_name: 'Packages::Debian::Publication', inverse_of: :distribution,
        foreign_key: :distribution_id
      has_many :packages, class_name: 'Packages::Debian::Package', through: :publications
    end
  end
end
