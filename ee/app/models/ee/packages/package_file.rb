# frozen_string_literal: true

module EE
  module Packages
    module PackageFile
      extend ActiveSupport::Concern

      EE_SEARCHABLE_ATTRIBUTES = %i[file_name].freeze

      prepended do
        include ::Geo::ReplicableModel
        include ::Geo::VerifiableModel
        include ::Gitlab::SQL::Pattern

        with_replicator ::Geo::PackageFileReplicator

        has_one :package_file_state,
          autosave: false,
          inverse_of: :package_file,
          foreign_key: :package_file_id,
          class_name: '::Geo::PackageFileState'

        delegate(*::Geo::VerificationState::VERIFICATION_METHODS, to: :package_file_state)

        after_update :geo_verify_replaced_file, if: :saved_change_to_file?

        def verification_state_object
          package_file_state
        end

        def package_file_state
          state = super || build_package_file_state
          state.package_file_id ||= id if id.present?
          state.package_file ||= self
          state
        end
      end

      class_methods do
        extend ::Gitlab::Utils::Override

        # Search for a list of package_files based on the query given in `query`.
        #
        # @param [String] query term that will search over package_file :file_name
        #
        # @return [ActiveRecord::Relation<Packages::PackageFile>] a collection of package files
        def search(query)
          return all if query.empty?

          fuzzy_search(query, EE_SEARCHABLE_ATTRIBUTES).limit(500)
        end

        override :selective_sync_scope
        def selective_sync_scope(node, **params)
          replicables = params.fetch(:replicables, all)
          replicables = replicables.primary_key_in(params[:primary_key_in]) if params[:primary_key_in].presence

          return replicables unless node.selective_sync?

          replicables
            .joins(:package)
            .where(packages_packages: { project_id: ::Project.selective_sync_scope(node).select(:id) })
        end

        override :verification_state_table_class
        def verification_state_table_class
          Geo::PackageFileState
        end

        override :verification_state_model_key
        def verification_state_model_key
          :package_file_id
        end
      end

      private

      # @note A service can replace the file after its first checksum, as npm and Cargo do with
      #   their temporary file. Checksum it again so that secondaries compare with the new file.
      def geo_verify_replaced_file
        return unless ::Gitlab::Geo.primary?
        return unless replicator.class.verification_enabled?
        return unless in_verifiables?

        # After the commit, because a checksum that started earlier read the old file
        run_after_commit do
          replicator.verify_async
        rescue StandardError => err
          log_error('Geo could not mark the replaced package file for verification', err)
        end
      end
    end
  end
end
