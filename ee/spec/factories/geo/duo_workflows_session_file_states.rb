# frozen_string_literal: true

FactoryBot.define do
  factory :geo_duo_workflows_session_file_state, class: 'Geo::DuoWorkflowsSessionFileState' do
    association(:duo_workflows_session_file, factory: :duo_workflows_session_file)

    trait :checksummed do
      verification_checksum { 'abc' }
    end

    trait :checksum_failure do
      verification_failure { 'Could not calculate the checksum' }
    end
  end
end
