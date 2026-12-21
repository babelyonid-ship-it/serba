# frozen_string_literal: true

FactoryBot.define do
  factory :ai_group_oauth_app_disabled_user, class: 'Ai::GroupOauthAppDisabledUser' do
    group
    user
  end
end
