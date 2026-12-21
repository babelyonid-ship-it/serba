# frozen_string_literal: true

module Ai
  # A member disabled for every OAuth application their top-level group allows.
  # Deleting the row enables access again.
  class GroupOauthAppDisabledUser < ApplicationRecord
    self.table_name = 'ai_group_oauth_app_disabled_users'

    belongs_to :group, optional: false
    belongs_to :user, optional: false

    validates :user_id, uniqueness: { scope: :group_id }
    validate :group_is_top_level

    private

    def group_is_top_level
      return unless group && !group.root?

      errors.add(:group, _('must be a top-level group'))
    end
  end
end
