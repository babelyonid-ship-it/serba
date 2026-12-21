# frozen_string_literal: true

# noinspection RubyClassModuleNamingConvention - See https://handbook.gitlab.com/handbook/tools-and-tips/editors-and-ides/jetbrains-ides/code-inspection/why-are-there-noinspection-comments/
module EE
  module Types
    module CurrentUserType
      extend ActiveSupport::Concern

      prepended do
        field :workspaces,
          description: 'Workspaces owned by the current user.',
          resolver: ::Resolvers::RemoteDevelopment::WorkspacesResolver

        field :duo_chat_available, ::GraphQL::Types::Boolean,
          resolver: ::Resolvers::Ai::UserChatAccessResolver,
          experiment: { milestone: '16.8' },
          description: 'User access to AI chat feature.'

        field :duo_classic_chat_available, ::GraphQL::Types::Boolean,
          resolver: ::Resolvers::Ai::UserClassicChatAccessResolver,
          description: 'User access to GitLab Duo Chat (non-agentic) feature.'

        field :duo_code_suggestions_available, ::GraphQL::Types::Boolean,
          resolver: ::Resolvers::Ai::CodeSuggestionsAccessResolver,
          experiment: { milestone: '16.8' },
          description: 'User access to code suggestions feature.'

        field :duo_chat_available_features, [::GraphQL::Types::String],
          resolver: ::Resolvers::Ai::UserAvailableFeaturesResolver,
          experiment: { milestone: '17.6' },
          description: 'List of available features for AI chat.'

        field :code_suggestions_contexts, [::GraphQL::Types::String],
          resolver: ::Resolvers::Ai::UserCodeSuggestionsContextsResolver,
          experiment: { milestone: '17.9' },
          description: 'List of additional contexts enabled for Code Suggestions.'

        field :ai_user_memory,
          resolver: ::Resolvers::Ai::UserMemory::UserMemoryResolver,
          scopes: [:api, :read_api, :ai_workflows],
          experiment: { milestone: '19.7' },
          description: 'AI memory of the current user for a namespace or organization scope. ' \
            'Returns `null` if no memory is saved, if the user cannot use memory for the scope, ' \
            'if the namespace is not a top-level group, or if the `duo_user_memory` feature flag is disabled. ' \
            'With a token bound to a GitLab Duo Agent Platform session, also returns `null` if the scope is ' \
            'not the session\'s top-level group or organization, if the session has no human user behind it, ' \
            'if the session is a functional verification run, or if its flow keeps only metadata.'

        field :credits_usage, ::Types::GitlabSubscriptions::User::CreditsUsageType,
          null: true,
          resolver: ::Resolvers::GitlabSubscriptions::User::CreditsUsageResolver,
          experiment: { milestone: '19.4' },
          description: "GitLab Credits usage for the current user."
      end
    end
  end
end
