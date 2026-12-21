# frozen_string_literal: true

module Gitlab
  module Security
    module Orchestration
      # Builds the before/after_script that start a per-job Dependency Firewall proxy and report what
      # it blocked. JobProxyProcessor wraps them around each job when a policy applies.
      class ProjectDependencyFirewallJobProxy < ::Security::DependencyFirewall::JobInjection::Builder
        # Pinned glab release and the SHA-256 of each linux tarball, so the job verifies the download
        # before running it. Updated only when moving to a new glab release (bump all three together).
        CLI_VERSION = '1.140.0'
        CLI_SHA256_AMD64 = '122d79b077a23cebe169e9fc529b2fb94dcb7591babf9dfd6ece0ef32ef12b3c'
        CLI_SHA256_ARM64 = '1ba946e3599f9a32ffde4726c11aa9a24e7640ae80c6933a03e754e5600767b5'

        # Sibling .sh files so they can be shellcheck-linted and tested as shell; `scripts` prepends
        # the pinned version and checksums as shell variables.
        PROXY_BOOTSTRAP = File.read(File.join(__dir__, 'project_dependency_firewall_job_proxy_bootstrap.sh')).freeze
        SUMMARY_AFTER_SCRIPT = File.read(File.join(__dir__, 'project_dependency_firewall_job_proxy_summary.sh')).freeze

        private

        def enabled?
          ::Feature.enabled?(:dependency_firewall_native_enablement_proxy, project)
        end

        def build_scripts
          # Set even when enforcing, so a DFW_QUIET CI/CD variable can't silence the job.
          # Both scripts get it: after_script is a fresh shell.
          quiet = enforced? ? "DFW_QUIET=\n" : "DFW_QUIET=1\n"
          pins = "#{quiet}DFW_CLI_VERSION=#{CLI_VERSION}\n" \
            "DFW_CLI_SHA256_AMD64=#{CLI_SHA256_AMD64}\n" \
            "DFW_CLI_SHA256_ARM64=#{CLI_SHA256_ARM64}\n"

          { before_script: ["#{pins}#{PROXY_BOOTSTRAP}"], after_script: ["#{quiet}#{SUMMARY_AFTER_SCRIPT}"] }
        end
      end
    end
  end
end
