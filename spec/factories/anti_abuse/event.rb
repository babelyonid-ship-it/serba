# frozen_string_literal: true

FactoryBot.define do
  factory :abuse_event, class: '::AntiAbuse::Event' do
    abuse_report
    user { abuse_report.user }
    category { :spam }
    source { :spamcheck }

    after(:build) do |event|
      event.organization_id ||= event.abuse_report.organization_id
    end
  end
end
