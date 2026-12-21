# frozen_string_literal: true

module DependencyManagement
  module SecurityUpdate
    # Decides whether a refresh may overwrite a remediation branch with a forced commit.
    module BranchOwnership
      # The reasons a {.hold} has, each with its own pause note.
      HOLD_REASONS = %i[human_owned history_unchecked].freeze

      # Unlike a Gitaly failure, these causes of an unchecked history last until someone acts on the branch.
      LASTING_CAUSES = %i[no_merge_base too_many_commits bot_version_too_old].freeze
      MAX_COMMITS = 100
      MAX_DIFF_VERSIONS = 20
      private_constant :LASTING_CAUSES, :MAX_COMMITS, :MAX_DIFF_VERSIONS

      # Why a refresh must leave a branch alone. Only a :history_unchecked hold has a cause.
      Hold = Struct.new(:reason, :cause) do
        def lasting?
          reason == :human_owned || LASTING_CAUSES.include?(cause)
        end
      end

      class << self
        # @param project [Project]
        # @param branch [String] the remediation branch
        # @param service_account [User] the account the refresh pushes as
        # @return [Boolean] true when a forced commit to the branch would be accepted
        # @note A refresh is a forced update, which can_push_to_branch? does not cover on a protected branch.
        #   A policy bypass for the service account is not read, so such a branch is skipped rather than refreshed.
        def writable?(project:, branch:, service_account:)
          return false unless ::Gitlab::UserAccess.new(service_account, container: project).can_push_to_branch?(branch)
          return true unless ::ProtectedBranch.protected?(project, branch) && project.repository.branch_exists?(branch)

          ::ProtectedBranch.allow_force_push?(project, branch) && !force_push_blocked_by_policy?(project, branch)
        end

        # @note For a caller that only explains the hold, and does not decide when to check the branch again.
        def hold_reason(project:, branch:, service_account:, tip: nil)
          hold(project: project, branch: branch, service_account: service_account, tip: tip)&.reason
        end

        # @note The branch's whole diff decides, whoever wrote the commits in between, so a rebase, or a
        #   revert that leaves exactly the bot's change, loses nothing to a forced commit.
        def hold(project:, branch:, service_account:, tip: nil)
          merge_request = project.merge_requests.opened.from_project(project).by_source_branch(branch).first
          return unless merge_request

          tip ||= project.repository.commit(branch)
          unless tip
            # nil also on a Gitaly failure, so only a branch that is gone lets the refresh go ahead.
            return history_unchecked(:tip_unreadable, merge_request) if project.repository.branch_exists?(branch)

            return
          end

          history_hold(project, merge_request, tip, service_account)
        # The signature lookup raises Gitaly's own errors rather than a Gitlab::Git one.
        rescue ::Gitlab::Git::BaseError, ::GRPC::BadStatus => e
          ::Gitlab::ErrorTracking.track_exception(e, project_id: project.id, merge_request_iid: merge_request.iid)
          history_unchecked(:git_error, merge_request)
        end

        # @param merge_request [MergeRequest]
        # @param service_account [User]
        # @return [ActiveSupport::TimeWithZone, nil] when the newest recent version whose head commit the
        #   service account wrote was recorded
        def last_bot_version_created_at(merge_request:, service_account:)
          last_bot_version(merge_request.project, recent_versions(merge_request), service_account)&.created_at
        end

        private

        def history_hold(project, merge_request, tip, service_account)
          # The merge request's target, not the default branch, as its diff versions were taken against it.
          target_sha = project.repository.commit(merge_request.target_branch)&.sha
          return history_unchecked(:target_missing, merge_request) unless target_sha

          base = project.repository.merge_base(target_sha, tip.sha)
          return history_unchecked(:no_merge_base, merge_request) unless base

          commits = project.repository.commits_between(base, tip.sha, limit: MAX_COMMITS)
          return history_unchecked(:too_many_commits, merge_request) if commits.size >= MAX_COMMITS

          preload_signatures(commits)
          return if commits.all? { |commit| bot_commit?(commit, service_account) }

          versions = recent_versions(merge_request)
          bot_version = last_bot_version(project, versions, service_account)
          if bot_version.nil? && versions.size >= MAX_DIFF_VERSIONS
            return history_unchecked(:bot_version_too_old, merge_request)
          end

          Hold.new(:human_owned) unless bot_version && same_change?(project, base, tip.sha, bot_version)
        end

        def history_unchecked(cause, merge_request)
          ::Gitlab::AppLogger.info(
            message: 'DependencyManagement: cannot check the history of the remediation branch',
            cause: cause,
            Labkit::Fields::GL_PROJECT_ID => merge_request.project_id,
            merge_request_iid: merge_request.iid
          )

          Hold.new(:history_unchecked, cause)
        end

        # @param project [Project]
        # @param branch [String]
        # @return [Boolean]
        # @note The same branches {Gitlab::Checks::Security::PolicyCheck} rejects a forced update to.
        def force_push_blocked_by_policy?(project, branch)
          return false unless project.licensed_feature_available?(:security_orchestration_policies)

          branch.in?(
            ::Security::SecurityOrchestrationPolicies::ProtectedBranchesPushService.new(project: project).execute
          )
        end

        # @param merge_request [MergeRequest]
        # @return [Array<MergeRequestDiff>] newest first
        def recent_versions(merge_request)
          merge_request.merge_request_diffs.recent(MAX_DIFF_VERSIONS).to_a
        end

        # @note Picks the newest version whose head commit the service account wrote. The head commits are loaded
        #   in one Gitaly call, and commits_by does not keep their order.
        def last_bot_version(project, versions, service_account)
          versions = versions.select { |version| version.base_commit_sha && version.head_commit_sha }
          heads = project.repository.commits_by(oids: versions.map(&:head_commit_sha).uniq).index_by(&:id)
          preload_signatures(heads.values)

          versions.find do |version|
            head = heads[version.head_commit_sha]
            head && bot_commit?(head, service_account)
          end
        end

        # @param project [Project]
        # @param base [String] the merge base of the branch and its target
        # @param tip_sha [String] the head of the branch
        # @param version [MergeRequestDiff] the service account's last version
        # @return [Boolean] true when the branch's diff since the merge base is the change in that version
        # @note Context-free on both sides, so a rebase onto a target that edited a line near the change
        #   still matches. Recomputed rather than read from MergeRequestDiff#patch_id_sha, which is stored
        #   with context.
        def same_change?(project, base, tip_sha, version)
          # An empty diff has no patch ID, and two empty diffs must not match.
          branch_patch_id = patch_id(project, base, tip_sha)
          return false if branch_patch_id.blank?

          branch_patch_id == patch_id(project, version.base_commit_sha, version.head_commit_sha)
        end

        # @note Read from the raw repository, as Repository#get_patch_id turns a Gitaly failure into nil, which
        #   would hold the branch as human_owned. An empty diff has no patch ID and is not a failure.
        def patch_id(project, old_revision, new_revision)
          project.repository.raw_repository.get_patch_id(old_revision, new_revision, context_free: true)
        rescue ::Gitlab::Git::CommandError => e
          raise unless e.message.include?('no difference between old and new revision')
        end

        # @note The committer is checked too, so a person amending a bot commit owns it. A commit GitLab signed
        #   carries GitLab's own committer, so its author stands in. A person can set the bot's author on such a
        #   commit, but could already set both emails on a push. Call {.preload_signatures} on the set first.
        def bot_commit?(commit, service_account)
          return false unless bot_email?(commit.author_email, service_account)

          bot_email?(commit.committer_email, service_account) || commit.signature&.verified_system? || false
        end

        # @note Queues every signature lookup before bot_commit? reads one, so they load in one Gitaly call.
        def preload_signatures(commits)
          commits.each(&:signed_commit)
        end

        # @param email [String, nil]
        # @param service_account [User]
        # @return [Boolean]
        # @note any_email? matches the private commit email by account ID, so a renamed account still matches.
        def bot_email?(email, service_account)
          email.present? && service_account.any_email?(email)
        end
      end
    end
  end
end
