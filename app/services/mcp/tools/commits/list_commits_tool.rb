# frozen_string_literal: true

module Mcp
  module Tools
    module Commits
      class ListCommitsTool < Mcp::Tools::Base::GraphqlTool
        include Mcp::Tools::Concerns::ResourceFinder
        include Mcp::Tools::Concerns::UrlParser
        include ::Gitlab::Utils::StrongMemoize

        PARENT_PARAMS = %i[url project_id].freeze
        GITALY_COMMAND_ERROR_MESSAGE = 'ListCommits: Gitlab::Git::CommandError'

        def self.stats_max_first
          @stats_max_first ||= ::Types::Repositories::CommitType
            .fields['diffStatsSummary']
            .extensions
            .find { |ext| ext.is_a?(::Gitlab::Graphql::Limit::FieldCallCount) }
            .options[:limit]
        end

        register_version VERSIONS[:v0_1_0], {
          graphql_operation: load_graphql('commits/list_commits.query.graphql')
        }

        def governed_containers
          [project]
        end

        def build_variables
          with_stats = params[:with_stats] || false
          raise ArgumentError, 'Project has no default branch; provide ref_name.' if ref.blank?

          {
            fullPath: project.full_path,
            ref: ref,
            path: params[:path],
            author: params[:author],
            committedAfter: params[:since],
            committedBefore: params[:until],
            firstParent: params[:first_parent],
            order: params[:order]&.upcase,
            withStats: with_stats,
            first: resolve_first(with_stats),
            after: params[:after]
          }.compact
        end

        private

        def project
          resolve_project
        end
        strong_memoize_attr :project

        def ref
          params[:ref_name].presence || project.default_branch
        end
        strong_memoize_attr :ref

        def resolve_first(with_stats)
          return params[:first] || ::Mcp::Tools::Concerns::CursorPagination::DEFAULT_PAGE_SIZE unless with_stats

          cap = self.class.stats_max_first
          first = params[:first] || cap

          if first > cap
            raise ArgumentError,
              "with_stats can be requested for at most #{cap} commits per page; set first to #{cap} or less."
          end

          first
        end

        def resolve_project
          provided = PARENT_PARAMS.select { |key| params[key].present? }

          raise ArgumentError, 'Provide exactly one of: url or project_id' unless provided.one?

          identifier = provided.first == :url ? parse_parent_url(params[:url])[:path] : params[:project_id]

          find_parent_by_id_or_path!(:project, identifier)
        end

        def process_result(result)
          return ref_not_found_error if unknown_ref_error?(result)

          processed_result = super
          return processed_result if processed_result[:isError]

          repository = processed_result[:structuredContent]['repository']
          unless repository
            return ::Mcp::Tools::Base::Response.error(
              'Operation returned no data', reason: ::Mcp::Tools::Base::Response::Reason::UNAUTHORIZED
            )
          end

          commits = repository['commits']
          return ::Mcp::Tools::Base::Response.error('Operation returned no data') unless commits

          formatted_content = [{ type: 'text', text: Gitlab::Json.dump(commits) }]
          ::Mcp::Tools::Base::Response.success(formatted_content, commits)
        end

        # @note The resolver masks Gitaly's "bad revision" as a generic command error, so confirm the ref is missing.
        def unknown_ref_error?(result)
          messages = extract_error_messages(Array(result['errors']))
          return false unless messages.include?(GITALY_COMMAND_ERROR_MESSAGE)

          ::Gitlab::Git::Commit.find_commit(project.repository.raw_repository, ref).nil?
        rescue ::Gitlab::Git::BaseError
          false
        end

        def ref_not_found_error
          ::Mcp::Tools::Base::Response.error(
            "Ref '#{ref}' not found in project #{project.full_path}. " \
              'Pass an existing branch name, tag name, or commit SHA as ref_name.',
            reason: ::Mcp::Tools::Base::Response::Reason::NOT_FOUND
          )
        end

        def resource_not_found_error
          ::Mcp::Tools::Base::Response.error(
            'Project not found or inaccessible', reason: ::Mcp::Tools::Base::Response::Reason::NOT_FOUND
          )
        end
      end
    end
  end
end
