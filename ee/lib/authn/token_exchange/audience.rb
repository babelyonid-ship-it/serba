# frozen_string_literal: true

module Authn
  module TokenExchange
    # An audience POST /token_exchange can mint tokens for. Each modular service
    # joins by adding an entry to .all rather than a branch in the endpoint, so the
    # endpoint stays generic and iam-sts can take over the same contract. An entry
    # only declares what it is: name, lifetime, extra audiences and who may use it.
    # Which organization a token speaks for is not its business, see
    # OrganizationResolver.
    class Audience
      # What a resource-bound audience grants on the named resource. actions maps each action to the caller's
      # ability and the token scopes that grant it, besides api, which grants all. A session, job token, CI/CD ID
      # token or granular token grants nothing, see credential_can_grant?. authorization_details builds the claim.
      Resource = Struct.new(:model, :read_ability, :global_ability, :actions, :default_actions,
        :authorization_details, :enabled_for, :by_full_path, keyword_init: true) do
        # Audience#enabled? gates on the user before the record is found; this gates on the record.
        def enabled_for?(record)
          enabled_for.nil? || enabled_for.call(record)
        end

        # @param path [String]
        # @return [ApplicationRecord, nil] nil when the resource takes only a global ID
        # @note Follows redirects, so a renamed project's old path still works.
        def find_by_full_path(path)
          return unless by_full_path

          model.find_by_full_path(path, follow_redirects: true)
        end
      end

      BENCH_DEV_AUDIENCE_ENV = 'GITLAB_TOKEN_EXCHANGE_BENCH_DEV_AUDIENCE'

      attr_reader :name, :max_ttl, :resource

      def self.all
        @all ||= [
          new(
            name: 'gitlab-artifact-registry',
            max_ttl: 12.hours.to_i,
            # Artifact Registry needs Relationships/Lookup API access.
            extra_audiences: [TokenIssuer::DATA_ACCESS_AUDIENCE]
          ),
          new(
            name: 'gitlab-autoflow',
            max_ttl: 12.hours.to_i,
            # The holder can start workflows in its organization's namespace, so only flagged users
            # may mint it, and not from CI jobs, which run as whoever started them. IAM delegation
            # replaces this: https://gitlab.com/gitlab-org/primitives/trigger/-/merge_requests/10
            enabled: ->(user) { Feature.enabled?(:token_exchange_autoflow_audience, user) },
            job_token_allowed: false
          ),
          new(
            name: 'gitlab-repositories',
            # Checked only when minted, so revoking access doesn't reach a token already out,
            # and the lifetime is all that bounds that window. Workhorse reuses each token for its lifetime.
            max_ttl: 15.minutes.to_i,
            enabled: ->(user) { Feature.enabled?(:repositories_token_exchange, user) },
            resource: Resource.new(
              model: ::Project,
              # The user flag alone would let a user mint for any project they can see, including ones whose groups
              # depend on Git access checks minting doesn't run yet: https://gitlab.com/gitlab-org/gitlab/-/work_items/640749
              enabled_for: ->(project) { Feature.enabled?(:repositories_token_exchange_project, project) },
              read_ability: :read_project,
              # Git access can be withheld from a user, which Git over HTTP and SSH check first.
              global_ability: :access_git,
              actions: {
                'read' => { ability: :download_code, scopes: %i[read_repository write_repository] },
                'write' => { ability: :push_code, scopes: %i[write_repository] }
              },
              default_actions: %w[read],
              authorization_details: AuthorizationDetails::Repository
            )
          ),
          new(
            name: 'gitlab-gitregister',
            max_ttl: 5.minutes.to_i,
            enabled: ->(user) { Feature.enabled?(:gitregister_token_exchange, user) },
            # Authorship for headless callers is undecided: https://gitlab.com/gitlab-org/gitregister/-/work_items/29
            humans_only: true,
            resource: Resource.new(
              model: ::Project,
              # The user flag alone would let a user mint for any project they can reach, including ones whose groups
              # depend on Git access checks minting doesn't run yet: https://gitlab.com/gitlab-org/gitregister/-/work_items/61
              enabled_for: ->(project) { Feature.enabled?(:gitregister_token_exchange_project, project) },
              # The push hook knows its remote by path, and a token that can push may not look up the ID.
              by_full_path: true,
              read_ability: :read_project,
              global_ability: :access_git,
              actions: {
                'read' => { ability: :read_agent_transcript, scopes: [] },
                'write' => { ability: :create_agent_transcript, scopes: %i[write_repository] }
              },
              default_actions: %w[read],
              authorization_details: AuthorizationDetails::AgentTranscripts
            )
          ),
          new(
            # Shared by every bench service on a development cluster such as caproni, so a token for one works at
            # all of them. A bench service accepts it only when its issuer config sets `development_cluster`, which
            # production configs never set: https://gitlab.com/gitlab-org/lab-bench/bench/-/work_items/158
            name: 'gitlab-bench-dev',
            max_ttl: 15.minutes.to_i,
            enabled: ->(_user) { bench_dev_audience_enabled? },
            job_token_allowed: false
          )
        ].freeze
      end

      # @note Caproni runs Rails in production mode like any customer install, so the cluster marks itself with an
      #   environment variable rather than Rails.env. Caproni sets it in its Helm values, where a feature flag would
      #   need enabling in the database after every setup.
      def self.bench_dev_audience_enabled?
        Gitlab::Utils.to_boolean(ENV[BENCH_DEV_AUDIENCE_ENV], default: false)
      end

      def self.find(name)
        all.find { |audience| audience.name == name }
      end

      def self.names
        all.map(&:name)
      end

      def initialize(
        name:, max_ttl:, extra_audiences: [], enabled: ->(_user) { true }, job_token_allowed: true, humans_only: false,
        resource: nil
      )
        # Only the resource grant enforces humans_only, so an audience without a resource would ignore it.
        raise ArgumentError, 'humans_only needs a resource' if humans_only && resource.nil?

        @name = name
        @max_ttl = max_ttl
        @extra_audiences = extra_audiences
        @enabled = enabled
        @job_token_allowed = job_token_allowed
        @humans_only = humans_only
        @resource = resource
      end

      # The `aud` claim: this audience plus any the service also needs.
      def audiences
        [name, *@extra_audiences]
      end

      # Whether this user may mint for the audience, typically a feature flag. A resource-bound audience's
      # Resource#enabled_for? then decides per record.
      def enabled?(user)
        @enabled.call(user)
      end

      # Whether a CI job may mint for it. A job runs as the user who started it.
      def job_token_allowed?
        @job_token_allowed
      end

      # @return [Boolean] true when project bots and service accounts may not mint for it
      def humans_only?
        @humans_only
      end
    end
  end
end
