# frozen_string_literal: true

FactoryBot.define do
  factory :ai_model_boundary, class: 'Ai::ModelBoundary' do
    namespace { association(:group) unless project }

    trait :for_group do
      namespace { association(:group) }
    end

    trait :for_project do
      project { association(:project) }
    end
  end
end
