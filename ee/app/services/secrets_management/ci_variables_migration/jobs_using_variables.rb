# frozen_string_literal: true

module SecretsManagement
  module CiVariablesMigration
    # Finds the jobs of the default branch's CI/CD configuration that reference given variables,
    # with includes, `extends:`, anchors and `!reference` resolved. A job also references a variable
    # through a top-level `variables:` entry that it inherits and references.
    #
    # @note Misses a variable that only a script file or a tool reads from the environment.
    class JobsUsingVariables
      include Gitlab::Utils::StrongMemoize

      CACHE_EXPIRES_IN = 10.minutes
      NO_CONFIGURATION = { jobs: {}, variables: {} }.freeze

      def initialize(project, current_user)
        @project = project
        @current_user = current_user
      end

      # @note Cached for the commit and the user, so page loads don't expand the configuration again. Returns nil
      #   when expanding the configuration timed out, so callers can tell it apart from no jobs.
      def for(keys)
        Rails.cache.fetch(cache_key(keys), expires_in: CACHE_EXPIRES_IN, skip_nil: true) do
          next unless configuration

          keys.index_with do |key|
            aliases = top_level_aliases(key)

            configuration[:jobs].filter_map do |name, job|
              name.to_s if references?(job, reference_pattern([key, *inherited(job, aliases)]))
            end
          end
        end
      end

      private

      attr_reader :project, :current_user

      def sha
        project.commit&.sha
      end
      strong_memoize_attr :sha

      def cache_key(keys)
        [
          'secrets_management', 'ci_variables_migration', 'jobs_using_variables',
          project.id, sha, current_user.id, OpenSSL::Digest::SHA256.hexdigest(keys.sort.join("\n"))
        ]
      end

      # @note A timeout can pass on the next try, so it gives nil, which isn't cached.
      def configuration
        content = Gitlab::Ci::ProjectConfig.new(project: project, sha: sha).content if sha
        return NO_CONFIGURATION unless content

        config = Gitlab::Ci::Config.new(content, project: project, sha: sha, ref: project.default_branch,
          user: current_user)
        config.valid? ? { jobs: config.jobs, variables: config.variables } : NO_CONFIGURATION
      rescue Gitlab::Ci::Config::TimeoutError
        nil
      rescue Gitlab::Ci::Config::ConfigError
        NO_CONFIGURATION
      end
      strong_memoize_attr :configuration

      # @note The top-level variables whose value references the key, directly or through each other.
      #   Each pass adds at least one name, so variables that reference each other end the loop.
      def top_level_aliases(key)
        variables = configuration[:variables]
        aliases = []

        loop do
          pattern = reference_pattern([key, *aliases])
          added = (variables.keys - aliases).select { |name| pattern.match?(variables[name].to_s) }
          break aliases if added.empty?

          aliases += added
        end
      end

      # @note A job reads a top-level variable only when it inherits it and doesn't set its own.
      def inherited(job, names)
        case job[:root_variables_inheritance]
        when true then names - job[:job_variables].to_h.keys
        when Array then (names & job[:root_variables_inheritance]) - job[:job_variables].to_h.keys
        else []
        end
      end

      # @note Matches `$KEY`, `${KEY}` and `%KEY%`, but not `$KEY_2` for `KEY`.
      def reference_pattern(keys)
        names = Regexp.union(keys)

        /\$#{names}(?![A-Za-z0-9_])|\$\{#{names}\}|%#{names}%/
      end

      def references?(value, pattern)
        case value
        when Hash then value.any? { |key, item| key != :secrets && references?(item, pattern) }
        when Array then value.any? { |item| references?(item, pattern) }
        when String then pattern.match?(value)
        else false
        end
      end
    end
  end
end
