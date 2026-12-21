# frozen_string_literal: true

module Gitlab
  module GitalyClient
    class PraefectInfoService
      include WithFeatureFlagActors

      def initialize(repository)
        @repository = repository
        @gitaly_repo = repository.gitaly_repository
        @storage = repository.storage

        self.repository_actor = repository
      end

      def replicas
        request = Gitaly::RepositoryReplicasRequest.new(repository: @gitaly_repo)

        gitaly_client_call(@storage, :praefect_info_service, :repository_replicas, request, timeout: GitalyClient.fast_timeout)
      end

      def repository_metadata
        request = Gitaly::GetRepositoryMetadataRequest.new(
          path: Gitaly::GetRepositoryMetadataRequest::Path.new(
            virtual_storage: @gitaly_repo.storage_name,
            relative_path: @gitaly_repo.relative_path
          )
        )

        gitaly_client_call(@storage, :praefect_info_service, :get_repository_metadata, request, timeout: GitalyClient.fast_timeout)
      end
    end
  end
end
