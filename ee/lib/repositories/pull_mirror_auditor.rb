# frozen_string_literal: true

module Repositories
  # Records audit events when the pull mirror of a project is created, updated
  # or destroyed. Build it before the project changes, so it can compare the
  # configuration before and after.
  #
  # @note The import URL usually embeds credentials, so the URL is only recorded
  #   as `Project#safe_import_url`. Changes to credentials and SSH host keys are
  #   recorded by name, without their values.
  class PullMirrorAuditor
    CREATED = 'pull_mirror_created'
    UPDATED = 'pull_mirror_updated'
    DESTROYED = 'pull_mirror_destroyed'

    SECRET_CREDENTIALS = %i[user password ssh_private_key].freeze
    DEFAULT_AUTH_METHOD = 'password'

    def initialize(current_user, project)
      @current_user = current_user
      @project = project
      @previously_enabled = enabled?
      @previous_configuration = configuration
      @previous_unrecorded_values = unrecorded_values
    end

    # @note A pull mirror is a setting of the project, not a record: enabling it
    #   creates the mirror and disabling it destroys the mirror. An update
    #   records one event for each setting that changed.
    def execute
      if previously_enabled && enabled?
        changes.each { |details| audit(UPDATED, change_message(details), details) }
      elsif enabled?
        audit_created
      elsif previously_enabled
        url = previous_configuration[:url]

        audit(DESTROYED, "Deleted pull mirror from #{url}", previous_configuration)
      end
    end

    private

    attr_reader :current_user, :project, :previously_enabled, :previous_configuration, :previous_unrecorded_values

    def audit_created
      current_configuration = configuration

      audit(CREATED, "Created pull mirror from #{current_configuration[:url]}", current_configuration)
    end

    def audit(name, message, additional_details)
      ::Gitlab::Audit::Auditor.audit(
        name: name,
        author: current_user,
        scope: project,
        target: project,
        target_details: project.full_path,
        message: message,
        additional_details: additional_details
      )
    end

    # @note Reads the stored setting: `Project#mirror` is also false while pull
    #   mirroring is unavailable, which is not a change to the configuration.
    def enabled?
      project[:mirror]
    end

    # @note The settings that decide what is pulled, from where and as whom.
    #   The sync status changes on every pull and is not configuration.
    def configuration
      return {} unless enabled?

      {
        url: safe_url,
        mirror_user_id: project.mirror_user_id,
        auth_method: credentials[:auth_method].presence || DEFAULT_AUTH_METHOD,
        only_mirror_protected_branches: project.only_mirror_protected_branches?,
        mirror_branch_regex: project.mirror_branch_regex.presence,
        mirror_overwrites_diverged_branches: project.mirror_overwrites_diverged_branches?,
        mirror_trigger_builds: project.mirror_trigger_builds?
      }
    end

    # @note A stored URL that cannot be parsed must not block the update.
    def safe_url
      project.safe_import_url
    rescue Addressable::URI::InvalidURIError
      nil
    end

    # @note Only compared to detect a change, never recorded.
    def unrecorded_values
      return {} unless enabled?

      stored = credentials

      {
        credentials: stored.slice(*SECRET_CREDENTIALS).compact_blank,
        host_keys: stored[:ssh_known_hosts].presence
      }
    end

    # @note Credentials that cannot be decrypted must not block the update,
    #   as in `Project#unsafe_import_url`.
    def credentials
      (project.import_data&.credentials || {}).symbolize_keys
    rescue StandardError
      {}
    end

    def changes
      configuration_changes + unrecorded_value_changes
    end

    def configuration_changes
      configuration.filter_map do |setting, to|
        from = previous_configuration[setting]

        { change: setting.to_s, from: from, to: to } unless from == to
      end
    end

    def unrecorded_value_changes
      unrecorded_values.filter_map do |setting, value|
        { change: setting.to_s } if previous_unrecorded_values[setting] != value
      end
    end

    def change_message(details)
      from = details[:from].to_s.presence
      to = details[:to].to_s.presence
      message = ["Changed pull mirror #{details[:change]}"]
      message << "from #{from}" if from
      message << "to #{to || 'none'}" if from || to
      message.join(' ')
    end
  end
end
