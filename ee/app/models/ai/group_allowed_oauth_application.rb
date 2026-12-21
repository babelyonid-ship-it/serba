# frozen_string_literal: true

module Ai
  # CIMD clients are allowed by metadata URL, not id, because their application row is re-created
  # after it is deleted.
  class GroupAllowedOauthApplication < ApplicationRecord
    self.table_name = 'ai_group_allowed_oauth_applications'

    belongs_to :group, optional: false
    belongs_to :oauth_application, class_name: 'Authn::OauthApplication', optional: true

    # @note Matched by exact string, the same way GitLab finds a CIMD client's application.
    validates :cimd_url, format: { with: %r{\Ahttps://} }, allow_nil: true
    validates :cimd_url, bytesize: { maximum: -> { ::Authn::OauthApplication::CIMD_URL_MAX_BYTES } }
    validates :cimd_url, uniqueness: { scope: :group_id }, allow_nil: true
    validates :oauth_application_id, uniqueness: { scope: :group_id }, allow_nil: true
    validate :one_match_key
    # Checked only on change: a group that moves keeps its rows until transfer handling removes them,
    # see https://gitlab.com/gitlab-org/gitlab/-/work_items/647987.
    validate :group_is_top_level, if: :will_save_change_to_group_id?
    validate :oauth_application_is_allowable, if: :match_target_changed?

    private

    def match_target_changed?
      will_save_change_to_oauth_application_id? || will_save_change_to_group_id?
    end

    def one_match_key
      return if oauth_application.present? ^ cimd_url.present?

      errors.add(:base, _('Allow either an OAuth application or a client metadata document URL.'))
    end

    def group_is_top_level
      return unless group && !group.root?

      errors.add(:base, _('Only a top-level group can allow OAuth applications.'))
    end

    def oauth_application_is_allowable
      return unless oauth_application && group

      error = oauth_application_error
      errors.add(:base, error) if error
    end

    def oauth_application_error
      if oauth_application.cimd?
        _('Allow a client metadata document client by its URL.')
      elsif oauth_application.dynamic?
        _('A dynamically registered OAuth application cannot be allowed.')
      elsif oauth_application.organization_id != group.organization_id
        _('The OAuth application must belong to the same organization as the group.')
      elsif !instance_or_group_owned?
        _('The OAuth application must be an instance application or belong to the top-level group itself.')
      end
    end

    def instance_or_group_owned?
      return true if oauth_application.owner_id.nil?

      oauth_application.owner_type == 'Namespace' && oauth_application.owner_id == group_id
    end
  end
end
