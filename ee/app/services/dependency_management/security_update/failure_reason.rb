# frozen_string_literal: true

module DependencyManagement
  module SecurityUpdate
    # Maps the updater's failed_dependencies reasons to text a maintainer reads in the tracking table.
    # text_for returns only fixed sentences, never the updater's text, so callers can put them in Markdown as is.
    # KEPT_DEPENDENCY_TEXT takes a dependency name, which the caller escapes.
    module FailureReason
      RESOLVER_FAILURE_CLASS = 'Dependabot::DependencyFileNotResolvable'

      TEXTS = {
        RESOLVER_FAILURE_CLASS => 'The package manager could not resolve the dependencies with this update.',
        'Dependabot::PrivateSourceTimedOut' => 'A private package registry did not respond in time.',
        'Updater::AdvisoryNotApplicable' => 'No advisory covers the installed version.',
        'Updater::SecurityFixExcludedByPolicy' => 'A fixed version exists, but the upgrade policy does not allow it.',
        'Updater::SecurityFixBlockedByRequirements' =>
          "A fixed version exists, but the project's version requirements do not allow it.",
        'Updater::NoSecurityFixAvailable' => 'No fixed version is available yet.'
      }.freeze

      # Cargo re-raises its resolver failure as a HelperSubprocessFailed, so the message identifies it. The pattern
      # copies the updater's RESOLUTION_FAILURE_PATTERNS in lib/updater/commands/file_updater_command.rb, and it
      # matches a subprocess failure from any ecosystem.
      SUBPROCESS_FAILED = 'Dependabot::SharedHelpers::HelperSubprocessFailed'
      RESOLVER_FAILURE_MESSAGE = /failed to select a version|no matching version `/

      # The updater raises a plain RuntimeError for a stale advisory, so the message identifies it.
      STALE_ADVISORY = 'RuntimeError: Dependency not vulnerable!'
      STALE_ADVISORY_TEXT = 'The installed version is no longer affected by the advisory.'
      GENERIC_TEXT = 'The update could not be completed. The workload job log has the details.'

      # Only the updater's file update retry keeps one dependency in place of another, so only that stage names one.
      STAGE_FILE_UPDATE = 'file_update'
      KEPT_DEPENDENCY_TEXT = 'Could not be updated together with %{name}.'

      def self.text_for(reason)
        reason = reason.to_s
        return STALE_ADVISORY_TEXT if reason.start_with?(STALE_ADVISORY)

        # Class names hold `::`, so split at the colon and space that end the class.
        klass = reason.split(': ', 2).first.to_s.strip
        klass = RESOLVER_FAILURE_CLASS if klass == SUBPROCESS_FAILED && reason.match?(RESOLVER_FAILURE_MESSAGE)

        TEXTS.fetch(klass, GENERIC_TEXT)
      end

      def self.kept_dependency(stage:, name:)
        name if stage == STAGE_FILE_UPDATE && name.present?
      end
    end
  end
end
