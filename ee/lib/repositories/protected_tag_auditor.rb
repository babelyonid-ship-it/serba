# frozen_string_literal: true

module Repositories
  # Records audit events when a project's protected tag is created, updated or
  # removed. Protected tags control who can create matching tags, so these
  # events show who added, widened or removed that control.
  class ProtectedTagAuditor
    # A protected tag's state before an update or removal, which change or
    # delete the access level records. The grants (role, user, group and deploy
    # key IDs) are compared, because two users, groups or deploy keys can share a name.
    Snapshot = Struct.new(:name, :create_access_levels, :create_access_level_grants)

    GRANT_ATTRIBUTES = %i[access_level user_id group_id deploy_key_id].freeze

    def self.snapshot(protected_tag)
      access_levels = protected_tag.create_access_levels

      Snapshot.new(
        protected_tag.name,
        access_levels.map(&:humanize_for_audit),
        access_levels.map { |level| level.slice(*GRANT_ATTRIBUTES) }
      )
    end

    def initialize(current_user, protected_tag)
      @current_user = current_user
      @protected_tag = protected_tag
    end

    # @note Asks the auditor itself, so callers skip the snapshot under exactly
    #   the license check that would drop the event. That check ignores the
    #   event name, so one name serves create, update and remove.
    def audit_enabled?
      ::Gitlab::Audit::Auditor.new(
        name: 'protected_tag_updated', author: current_user, scope: protected_tag.project, target: protected_tag
      ).audit_enabled?
    end

    def created
      create_access_levels = self.class.snapshot(protected_tag).create_access_levels

      audit(
        name: 'protected_tag_created',
        message: "Added protected tag with [allowed to create: #{create_access_levels}]",
        additional_details: { create_access_levels: create_access_levels }
      )
    end

    def updated(previous)
      current = self.class.snapshot(protected_tag)

      audit_change('name', previous.name, current.name) if previous.name != current.name

      return if previous.create_access_level_grants == current.create_access_level_grants

      audit_change('allowed to create', previous.create_access_levels, current.create_access_levels)
    end

    def removed(previous)
      audit(
        name: 'protected_tag_removed',
        message: 'Unprotected tag',
        additional_details: { create_access_levels: previous.create_access_levels }
      )
    end

    private

    attr_reader :current_user, :protected_tag

    def audit_change(change, from, to)
      audit(
        name: 'protected_tag_updated',
        message: "Changed #{change} from #{from} to #{to}",
        additional_details: { change: change, from: from, to: to }
      )
    end

    def audit(name:, message:, additional_details:)
      ::Gitlab::Audit::Auditor.audit(
        name: name,
        author: current_user,
        scope: protected_tag.project,
        target: protected_tag,
        message: message,
        additional_details: additional_details
      )
    end
  end
end
