# frozen_string_literal: true

FactoryBot.define do
  factory :incident_management_oncall_participant, class: 'IncidentManagement::OncallParticipant' do
    rotation { association(:incident_management_oncall_rotation, **@overrides.slice(:project).compact) }
    association :user, factory: :user
    project { rotation.project }
    color_palette { IncidentManagement::OncallParticipant.color_palettes.first.first }
    color_weight { IncidentManagement::OncallParticipant.color_weights.first.first }

    trait :with_developer_access do
      after(:build) do |participant, _|
        participant.rotation.project.add_developer(participant.user)
      end
    end

    trait :removed do
      is_removed { true }
    end

    trait :utc do
      rotation { association(:incident_management_oncall_rotation, :utc, **@overrides.slice(:project).compact) }
    end
  end
end
