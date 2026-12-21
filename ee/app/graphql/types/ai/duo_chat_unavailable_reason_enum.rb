# frozen_string_literal: true

module Types
  module Ai
    class DuoChatUnavailableReasonEnum < BaseEnum
      graphql_name 'AiDuoChatUnavailableReason'
      description 'Reason GitLab Duo Chat is unavailable to the current user.'

      value 'NONE',
        description: 'No reason applies. GitLab Duo Chat is available to the user.',
        value: 'none'

      value 'DUO_TURNED_OFF',
        description: 'GitLab Duo is turned off for the project, the group, or the instance.',
        value: 'duo_turned_off'

      value 'IDENTITY_VERIFICATION_REQUIRED',
        description: 'User must verify their identity before they can use GitLab Duo.',
        value: 'identity_verification_required'

      value 'SUBSCRIPTION_EXPIRED',
        description: 'Subscription of the top-level group or the instance has expired.',
        value: 'subscription_expired'

      value 'DEFAULT_NAMESPACE_MISSING',
        description: 'No project or group was given and the user has no default GitLab Duo namespace. ' \
          'GitLab.com only.',
        value: 'default_namespace_missing'

      value 'TRIAL_EXPIRED',
        description: 'Trial of the top-level group or the instance has ended.',
        value: 'trial_expired'

      value 'TRIAL_PENDING',
        description: 'Trial for the top-level group is being set up. GitLab.com only.',
        value: 'trial_pending'

      value 'ACCESS_DENIED',
        description: 'User has no access to GitLab Duo Chat.',
        value: 'access_denied'
    end
  end
end
