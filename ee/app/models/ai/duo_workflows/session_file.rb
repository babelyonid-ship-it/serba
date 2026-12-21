# frozen_string_literal: true

module Ai
  module DuoWorkflows
    class SessionFile < ::ApplicationRecord
      include FileStoreMounter
      include ObjectStorable
      include ::Geo::ReplicableModel
      include ::Geo::VerifiableModel

      STORE_COLUMN = :file_store
      MAX_SIZE = 2.megabytes
      MAX_FILENAME_LENGTH = 255
      ALLOWED_CONTENT_TYPES = %w[image/png image/jpeg image/webp].freeze
      MAX_FILES_PER_USER = 1000

      self.table_name = :duo_workflows_session_files

      attribute :file_store, :integer, default: -> { SessionFileUploader.default_store }

      mount_file_store_uploader SessionFileUploader

      delegate(*::Geo::VerificationState::VERIFICATION_METHODS, to: :duo_workflows_session_file_state)

      with_replicator ::Geo::DuoWorkflowsSessionFileReplicator

      belongs_to :workflow, class_name: 'Ai::DuoWorkflows::Workflow', optional: true
      belongs_to :project, optional: true
      belongs_to :namespace, optional: true

      has_one :duo_workflows_session_file_state, autosave: false, inverse_of: :duo_workflows_session_file,
        class_name: 'Geo::DuoWorkflowsSessionFileState'

      scope :project_id_in, ->(ids) { where(project_id: ids) }
      scope :namespace_id_in, ->(ids) { where(namespace_id: ids) }

      populate_sharding_key :project_id, source: :workflow
      populate_sharding_key :namespace_id, source: :workflow

      # The workflow_id FK nullifies on delete, so both Rails and SQL deletes leave orphans for the cleanup worker.
      scope :orphaned, -> { where(workflow_id: nil) }
      scope :for_archived_workflows, -> { joins(:workflow).merge(Workflow.archived) }

      validates :size, presence: true, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: MAX_SIZE }
      validates :file, presence: true
      validate :filename_length
      # Direct upload skips the uploader's `before :cache` hooks, so the type is checked here instead.
      validates :content_type, presence: true, length: { maximum: 255 }, inclusion: { in: ALLOWED_CONTENT_TYPES }
      validate :user_below_file_count_limit, on: :create

      class << self
        extend ::Gitlab::Utils::Override

        def id_and_filename_pairs(ids)
          id_in(ids).limit(ids.size).pluck(:id, :file)
        end

        override :selective_sync_scope
        def selective_sync_scope(node, **params)
          replicables = params.fetch(:replicables, all)
          replicables = replicables.primary_key_in(params[:primary_key_in]) if params[:primary_key_in].present?

          return replicables unless node.selective_sync?

          if node.selective_sync_by_namespaces? || node.selective_sync_by_shards?
            project_ids = ::Project.selective_sync_scope(node).select(:id)
            namespace_ids = node.namespaces_for_group_owned_replicables.select(:id)
            replicables.project_id_in(project_ids).or(replicables.namespace_id_in(namespace_ids))
          elsif node.selective_sync_by_organizations?
            # EXISTS looks up each row's project or namespace by primary key. An IN subquery would
            # materialize every project and namespace in the organization, which takes minutes on large ones.
            organization_ids = node.organizations.select(:id)
            in_projects = ::Project.where(organization_id: organization_ids)
              .where(::Project.arel_table[:id].eq(arel_table[:project_id]))
            in_namespaces = ::Namespace.where(organization_id: organization_ids)
              .where(::Namespace.arel_table[:id].eq(arel_table[:namespace_id]))

            replicables.where_exists(in_projects).or(replicables.where_exists(in_namespaces))
          else
            raise ::Geo::Errors::UnknownSelectiveSyncType.new(selective_sync_type: node.selective_sync_type)
          end
        end

        override :verification_state_model_key
        def verification_state_model_key
          :duo_workflows_session_file_id
        end

        override :verification_state_table_class
        def verification_state_table_class
          ::Geo::DuoWorkflowsSessionFileState
        end
      end

      def verification_state_object
        duo_workflows_session_file_state
      end

      def duo_workflows_session_file_state
        super || build_duo_workflows_session_file_state
      end

      private

      def user_below_file_count_limit
        return unless workflow

        files_of_user = self.class.joins(:workflow).where(workflow: { user_id: workflow.user_id })
        return if files_of_user.limit(MAX_FILES_PER_USER).count < MAX_FILES_PER_USER

        errors.add(:base, :file_count_limit_reached,
          message: format(_('User has reached the limit of %{count} files'), count: MAX_FILES_PER_USER))
      end

      # Bytes, not chars: a local cache path is limited to 255 bytes, which also satisfies the char constraint.
      def filename_length
        return if file.filename.to_s.bytesize <= MAX_FILENAME_LENGTH

        errors.add(:file, format(_('name is too long (maximum is %{count} bytes)'), count: MAX_FILENAME_LENGTH))
      end
    end
  end
end
