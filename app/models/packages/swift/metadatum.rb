# frozen_string_literal: true

module Packages
  module Swift
    class Metadatum < ApplicationRecord
      self.primary_key = :package_id

      belongs_to :package, class_name: 'Packages::Swift::Package', inverse_of: :swift_metadatum
      belongs_to :project

      # Scopes and names are case-insensitive per the registry specification, so the
      # identifier is stored lowercased and looked up as a plain equality match. This
      # keeps the lookup off packages_packages, which cannot take another index.
      scope :for_project_and_identifier, ->(project, identifier) do
        where(project_id: project.id, identifier: identifier)
      end

      scope :order_by_package_id_desc, -> { order(package_id: :desc) }

      validates :package, presence: true
      validates :identifier, presence: true, length: { maximum: 255 }
      validates :version, presence: true, length: { maximum: 255 }
      validates :project_id, uniqueness: {
        scope: [:identifier, :version],
        message: 'already has a package with this identifier and version'
      }

      before_validation :set_identifier, unless: -> { identifier? }
      before_validation :set_version, unless: -> { version? }

      private

      def set_identifier
        self.identifier = package.name.downcase if package&.name
      end

      def set_version
        self.version = package.version if package&.version
      end
    end
  end
end
