# frozen_string_literal: true

FactoryBot.define do
  factory :duo_workflows_session_file, class: 'Ai::DuoWorkflows::SessionFile' do
    workflow { association(:duo_workflows_workflow) }
    size { 1.kilobyte }
    file { fixture_file_upload('spec/fixtures/dk.png', 'image/png') }
    content_type { 'image/png' }

    trait :remote_store do
      file_store { ObjectStorage::Store::REMOTE }
    end

    # The after_create_commit callback resets the state, so traits write to the state table after create.
    trait :verification_succeeded do
      after(:create) do |instance|
        state = instance.duo_workflows_session_file_state
        state.verification_checksum = 'abc'
        state.verification_state = Ai::DuoWorkflows::SessionFile.verification_state_value(:verification_succeeded)
        state.save!
      end
    end

    trait :verification_failed do
      after(:create) do |instance|
        state = instance.duo_workflows_session_file_state
        state.verification_failure = 'Could not calculate the checksum'
        state.verification_state = Ai::DuoWorkflows::SessionFile.verification_state_value(:verification_failed)
        state.save!
      end
    end
  end
end
