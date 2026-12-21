# frozen_string_literal: true

FactoryBot.modify do
  factory :project_member do
    trait :banned do
      after(:create) do |member, evaluator|
        unless member.owner?
          evaluator.association(
            :namespace_ban,
            namespace: member.member_namespace.root_ancestor,
            user: member.user,
            strategy: :create
          )
        end
      end
    end
  end
end
