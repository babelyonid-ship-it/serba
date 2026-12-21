# frozen_string_literal: true

FactoryBot.define do
  factory :ai_group_allowed_oauth_application, class: 'Ai::GroupAllowedOauthApplication' do
    group
    oauth_application { association(:oauth_application, :without_owner, organization: group.organization) }

    trait :cimd_url do
      oauth_application { nil }
      sequence(:cimd_url) { |n| "https://client#{n}.example.com/oauth/client.json" }
    end
  end
end
