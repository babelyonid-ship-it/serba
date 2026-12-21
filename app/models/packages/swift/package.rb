# frozen_string_literal: true

module Packages
  module Swift
    class Package < Packages::Package
      self.allow_legacy_sti_class = true

      has_one :swift_metadatum, inverse_of: :package, class_name: 'Packages::Swift::Metadatum'

      scope :for_project_and_identifier, ->(project, identifier) do
        joins(:swift_metadatum)
          .merge(::Packages::Swift::Metadatum.for_project_and_identifier(project, identifier))
      end

      validates :name, format: {
        with: Gitlab::Regex.swift_package_identifier_regex,
        message: 'must be a Swift package identifier in the form scope.name'
      }

      validates :version, format: {
        with: Gitlab::Regex.semver_regex,
        message: Gitlab::Regex.semver_regex_message
      }
    end
  end
end
