# frozen_string_literal: true

module Packages
  module Maven
    module Metadata
      class SyncWorker
        include ApplicationWorker

        data_consistency :always

        sidekiq_options retry: 3
        include Gitlab::Utils::StrongMemoize

        queue_namespace :package_repositories
        feature_category :package_registry

        deduplicate :until_executing
        idempotent!

        loggable_arguments 2

        SyncError = Class.new(StandardError)

        def perform(user_id, project_id, package_name)
          @user_id = user_id
          @project_id = project_id
          @package_name = package_name

          return unless valid?

          result = ::Packages::Maven::Metadata::SyncService.new(
            container: project,
            current_user: user,
            params: { package_name: @package_name }
          ).execute

          raise SyncError, result.message unless result.success?

          log_extra_metadata_on_done(:message, result.message)
        end

        private

        def valid?
          @package_name.present? && user.present? && project.present?
        end

        def user
          User.find_by_id(@user_id)
        end
        strong_memoize_attr :user

        def project
          Project.find_by_id(@project_id)
        end
        strong_memoize_attr :project
      end
    end
  end
end
