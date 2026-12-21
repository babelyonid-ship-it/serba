# frozen_string_literal: true

module Ai
  module DuoWorkflows
    module GitlabDuo
      # Answers an @GitLabDuo mention in an issue comment with the gitlab_duo/v1 flow on Workhorse.
      #
      # @GitLabDuo is the instance's Duo bot (Users::Internal#duo_code_review_bot). The bot only authors the
      # reply; the session runs with the mentioning user's permissions and bills as gitlab_duo/v1, so it is
      # counted apart from Code Review even though both answer to the same mention.
      class MentionService
        include ::Gitlab::InternalEventsTracking
        include ::Gitlab::Utils::StrongMemoize

        def initialize(note)
          @note = note
        end

        def execute
          track_internal_event(
            'mention_gitlabduo_in_issue_comment',
            user: note.author,
            project: note.project,
            additional_properties: { label: work_item_type, property: thread_visibility.to_s }
          )

          adapter = ::Ai::Messaging::Adapters::GitlabDuoNote.for_note(note, note_author_id: duo_bot.id)

          parts = build_parts
          return decline(adapter, :message_too_long) unless parts

          adapter.trigger(trigger_bundle(**parts))
        end

        private

        attr_reader :note

        def flow
          ::Ai::Catalog::FoundationalFlow.gitlab_duo_v1
        end

        def duo_bot
          ::Users::Internal.in_organization(note.project.organization_id).duo_code_review_bot
        end
        strong_memoize_attr :duo_bot

        def trigger_bundle(goal:, client_context:)
          ::Ai::Messaging::Adapters::Base::TriggerBundle.new(
            current_user: note.author,
            flow_reference: flow.foundational_flow_reference,
            project: note.project,
            goal: goal,
            client_context: client_context,
            resource: note.noteable,
            runtime: :workhorse,
            source_type: :flow_trigger,
            source_link: ::Gitlab::UrlBuilder.build(note)
          )
        end

        def decline(adapter, reason)
          adapter.deliver_error(callback_context: adapter.build_callback_context, error: reason)
        end

        def thread_visibility
          return :internal if note.internal?
          return :confidential if note.noteable.confidential?

          :public
        end

        def work_item_type
          note.noteable.work_item_type.base_type.to_s
        end

        # @note Like Developer's mention goal, only the earlier messages are shortened to fit. nil when even the
        #   comment that mentioned Duo cannot fit.
        def build_parts
          earlier = ::Ai::Notes::ConversationContextBuilder.new(note).build.without_newest
          parts = render_parts(earlier&.to_s)

          room = ::Ai::DuoWorkflows::Workflow::GOAL_MAX_LENGTH -
            ::Ai::Catalog::GoalTemplates::Base.collapsed_length_without_client_context(parts[:goal])
          return if room <= 0
          return parts if parts[:client_context].length <= room
          return unless earlier

          client_context, = earlier.render_within(room, min_kept: 0) { |text| render_parts(text)[:client_context] }
          { goal: parts[:goal], client_context: client_context } if client_context
        end

        def render_parts(earlier_messages)
          flow.goal_templates.parts(
            event_type: :mention,
            resource: note.noteable,
            user_input: note.note.to_s,
            params: {
              source_context: source_context,
              triggered_by_username: note.author.username,
              thread_visibility: thread_visibility,
              earlier_messages: earlier_messages
            }
          )
        end

        def source_context
          resource_url = ::Gitlab::UrlBuilder.build(note.noteable)

          [
            "Issue: #{resource_url}",
            "Title: #{CGI.escapeHTML(note.noteable.title.to_s)}",
            "Project: #{note.project.full_path} (ID: #{note.project_id})",
            "Comment: #{resource_url}#note_#{note.id}"
          ].join("\n")
        end
      end
    end
  end
end
