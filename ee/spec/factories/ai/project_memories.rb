# frozen_string_literal: true

FactoryBot.define do
  factory :ai_project_memory, class: 'Ai::ProjectMemory' do
    project
    user
    summary { 'Run `bundle exec rspec` with `--fail-fast` for large spec files' }
    content { 'Large spec files time out locally. Pass `--fail-fast` to stop at the first failure.' }

    trait :confidential do
      confidential { true }
    end

    trait :with_source_workflow do
      source_workflow { association(:duo_workflows_workflow, project: project, user: user) }
    end
  end
end
