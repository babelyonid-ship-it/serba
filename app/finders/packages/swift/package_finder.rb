# frozen_string_literal: true

module Packages
  module Swift
    class PackageFinder
      # Bounds the rows loaded for the in-Ruby precedence sort, mirroring the Cargo
      # registry's metadata finder. A package with more releases than this exposes
      # only its most recently published ones.
      MAX_VERSIONS = 500

      def initialize(project, scope:, name:)
        @project = project
        @scope = scope
        @name = name
      end

      def execute
        releases.sort_by { |package| precedence(package) }.reverse
      end

      private

      attr_reader :project, :scope, :name

      def releases
        ::Packages::Swift::Package
          .installable
          .for_project_and_identifier(project, identifier)
          .merge(::Packages::Swift::Metadatum.order_by_package_id_desc)
          .limit(MAX_VERSIONS)
          .select(:id, :version)
      end

      def identifier
        "#{scope}.#{name}".downcase
      end

      def precedence(package)
        [::Packages::SemVer.parse(package.version), package.version]
      end
    end
  end
end
