# frozen_string_literal: true

FactoryBot.define do
  factory :incident_management_oncall_shift, class: 'IncidentManagement::OncallShift' do
    participant do
      association(:incident_management_oncall_participant, :with_developer_access, **@overrides.slice(:project).compact)
    end
    rotation { participant.rotation }
    project { rotation.project }
    starts_at { rotation.starts_at }
    ends_at { starts_at + rotation.shift_cycle_duration }

    trait :utc do
      participant do
        association(
          :incident_management_oncall_participant, :utc, :with_developer_access, **@overrides.slice(:project).compact
        )
      end
    end
  end
end
