# frozen_string_literal: true

module Ai
  module ActiveContext
    module Code
      class Indexer < IndexerBase
        # Matched against the `error` field of gitlab-elasticsearch-indexer's `program aborted` line. First match wins.
        #
        # @note `gitalyClient.EachFileChangeBatched` calls the code chunker and vector store indexer for each batch, so
        #   their errors include its name. Keep `:chunker` and `:vector_store` before `:gitaly`.
        #   Keep `:timeout` first, as a deadline error also names the step that hit it.
        # @example A code chunker error, classified as `:chunker`
        #   chunkIndexer.gitalyClient.EachFileChangeBatched: bulkPut: chunk files: <cause>
        FAILURE_REASON_PATTERNS = [
          [:timeout, /context deadline exceeded/],
          [:chunker, /chunk files:/],
          [:vector_store, /index chunks:|delete chunkless paths:|vectorStoreIndexer\./],
          [:gitaly, /gitalyClient\.|NewGitalyClient/],
          [:connection, /\Aconnect to |\Acreate postgresql client:/]
        ].freeze

        def self.run!(active_context_repository, &block)
          new(active_context_repository).run(&block)
        end

        def run(&block)
          raise Error.new('Adapter not set', failure_reason: :connection) unless adapter

          # determine the commit-related values at the beginning of indexing
          # to ensure we are logging the correct values
          determine_shas_and_force_reindex_flag

          response_processor = IndexerResponseModifier.new(&block)
          stderr_output = []

          status = log_duration('Run indexer') do
            Gitlab::Popen.popen_with_streaming(command, nil, environment_variables) do |stream_type, line|
              case stream_type
              when :stdout
                response_processor.process_line(line)
              when :stderr
                stderr_output << line
              end
            end
          end

          if status.success?
            log_info('Indexer successful', status: status.exitstatus)
            return to_sha
          end

          if status.signaled? && deploy_signal?(status.termsig)
            log_info('Indexer interrupted', termsig: status.termsig)
            raise Interrupted, "Indexer interrupted by signal #{status.termsig}"
          end

          # A signal we do not treat as an interruption (e.g. SIGKILL) leaves exitstatus nil.
          # Fall back to the signal number in the message, so it still shows a cause.
          status_description = status.exitstatus || "signal #{status.termsig}"
          failure_reason = failure_reason_for(status, stderr_output)

          log_error(
            "Indexer failed",
            status: status.exitstatus,
            failure_reason: failure_reason.to_s,
            error_details: stderr_output.join
          )
          raise Error.new(
            "Indexer failed with status: #{status_description} and error: #{stderr_output.join}",
            failure_reason: failure_reason
          )
        end

        private

        attr_reader :from_sha, :to_sha, :force_reindex

        # Gitlab::SidekiqSignals forwards these same signals to the process group on deploy.
        def deploy_signal?(termsig)
          Gitlab::SidekiqSignals::REPLACE_SIGNALS.include?(Signal.signame(termsig))
        end

        def failure_reason_for(status, stderr_output)
          abort_error = program_aborted_error(stderr_output)
          return status.signaled? ? :killed : :unknown unless abort_error

          reason, _pattern = FAILURE_REASON_PATTERNS.find { |_reason, pattern| pattern.match?(abort_error) }
          reason || :unknown
        end

        def program_aborted_error(stderr_output)
          aborted_line = stderr_output.reverse_each.lazy
            .filter_map { |line| parse_stderr_line(line) }
            .find { |parsed| parsed['msg'] == 'program aborted' }

          aborted_line['error'].to_s if aborted_line
        end

        def parse_stderr_line(line)
          parsed = ::Gitlab::Json::SafeParser.parse(line)
          parsed if parsed.is_a?(Hash)
        rescue JSON::ParserError
          nil
        end

        def determine_shas_and_force_reindex_flag
          @to_sha = project_repository.commit&.id
          raise Error.new("Project repository commit not found", failure_reason: :missing_commit) unless @to_sha

          if force_push?
            @from_sha = project_repository.empty_tree_id
            @force_reindex = true
            return
          end

          @from_sha = last_indexed_commit
          @force_reindex = false
        end

        def force_push?
          if last_indexed_commit.blank? ||
              Gitlab::Git.blank_ref?(last_indexed_commit) ||
              last_indexed_commit == project_repository.empty_tree_id
            return false
          end

          !git_repository_contains_last_indexed_commit?
        end

        def last_indexed_commit
          @last_indexed_commit ||= active_context_repository.last_commit
        end

        def git_repository_contains_last_indexed_commit?
          log_duration('git_repository_contains_last_indexed_commit?') do
            last_indexed_commit.present? && project_repository.commit(last_indexed_commit).present?
          end
        end

        def options
          base_options.merge(
            {
              from_sha: from_sha,
              to_sha: to_sha,
              force_reindex: force_reindex,
              gitaly_config: gitaly_config,
              chunk_strategy: collection_class.collection_record.chunk_strategy,
              chunk_size: collection_class.collection_record.chunk_strategy_size
            }
          )
        end

        def gitaly_config
          {
            storage: project.repository_storage,
            relative_path: project_repository.relative_path,
            project_path: project.full_path
          }.merge(Gitlab::GitalyClient.connection_data(project.repository_storage, container: project))
        end

        def build_log_payload(message, extra_params = {})
          super(message, extra_params.merge(from_sha: from_sha, to_sha: to_sha))
        end
      end
    end
  end
end
