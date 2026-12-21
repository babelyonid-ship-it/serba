# frozen_string_literal: true

FactoryBot.define do
  factory :ml_model_version_metadata, class: '::Ml::ModelVersionMetadata' do
    model_version { association(:ml_model_versions, **@overrides.slice(:project).compact) }
    project { model_version.project }

    sequence(:name) { |n| "metadata_#{n}" }
    sequence(:value) { |n| "value#{n}" }
  end
end
