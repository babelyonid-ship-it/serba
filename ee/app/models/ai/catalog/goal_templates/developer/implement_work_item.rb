# frozen_string_literal: true

module Ai
  module Catalog
    module GoalTemplates
      class Developer
        # One goal for every event that asks the agent to implement a work item of any type.
        # An assignment and a status change differ only in who asked, not in the work.
        # With only_to_implement, the workplan applies only if the request is to implement the work
        # item, because the Mention goal also answers other requests.
        class ImplementWorkItem
          REQUEST = "@%{triggered_by_username} asked you to solve the following %{resource_name}: %{resource_url}"

          CLIENT_CONTEXT_TEMPLATE = <<~CONTEXT.strip
            Fetch the details and understand the problem thoroughly before writing any code. If it is a bug, find the root cause. Otherwise, work out what the change requires. Either way, find where in the codebase the relevant logic lives. If there are multiple possible approaches, reason about the tradeoffs and pick the simplest one that fully addresses the %{resource_name}. Implement your solution, verify it works, then create a merge request with your changes.%{workplan_section}

            When you have completed your work, @mention @%{triggered_by_username} in a comment on the %{resource_name} to notify them. Assign @%{triggered_by_username} as the assignee of the merge request unless told differently.%{description_lines_section}
          CONTEXT

          # The length cap keeps a 3.x goal under GOAL_MAX_LENGTH. The byte cap is on the text escaped twice, as in
          # the JSON envelope of a 4.x session, where a character such as < takes 7 bytes. Nothing earlier can be
          # shortened for an assignment, so a larger workplan is fetched instead. The size spec rebuilds the worst case.
          WORKPLAN_INLINE_MAX_LENGTH = 55_000
          WORKPLAN_INLINE_MAX_BYTESIZE = 88.kilobytes
          WORKPLAN_TAG = %r{<\s*/?\s*workplan\s*>}i

          # The trigger events whose sessions get this goal for a work item (Developer.handler_for).
          CLOSING_TRIGGER_EVENTS = %w[work_item assign].freeze

          # The goal gives the agent a closing line, so that the description shows that the merge
          # request closes the work item. GitLab also adds the closing link itself (closing_work_item).
          #
          # The goal gives the agent quick actions that copy the labels and the milestone of the
          # work item to the merge request. /copy_metadata does this in one line, but AI workflows
          # cannot use it (EE::QuickActions::InterpretService::ALLOWED_AI_QUICK_ACTIONS), and the
          # API then refuses the merge request.
          #
          # A quick action renders its argument as Markdown, so a title such as "Sprint #12" breaks
          # a name reference. So the lines refer to a label by ID and to a project milestone by URL.
          # Each selects that label or milestone, or nothing when the merge request cannot use it.
          # A group milestone has no such reference, so it gets a name reference. When Markdown
          # splits the name, the quick action selects nothing. When Markdown decodes the name,
          # it can select another milestone of the group.
          #
          # A line goes in only when all the lines fit in METADATA_MAX_LENGTH, because a milestone
          # title has no length limit.
          METADATA_MAX_LENGTH = 2_000
          # The goal leaves out a group milestone when its title has one of these:
          # - A quote, which ends a name reference.
          # - A line break, which splits the quick action.
          # - A backslash or an HTML entity, which Markdown decodes to another name.
          # - The tag of the trigger goal, which the full goal removes, so the name changes.
          UNNAMEABLE_TITLE = Regexp.union(/\R|"|\\|&#?\w+;/, Base::TRIGGER_GOAL_TAG)

          # The REST API does not return the workplan. Variables keep the query a constant,
          # so the spec can validate it against the schema.
          WORKPLAN_QUERY = <<~GRAPHQL.squish
            query($fullPath: ID!, $iid: String!) {
              project(fullPath: $fullPath) {
                workItems(iid: $iid) { nodes { features { agentPlan { content } } } }
              }
            }
          GRAPHQL

          def self.parts(resource:, params:, **_)
            Developer.request_parts(self, resource: resource, params: params)
          end

          def self.vars(resource:, params:, **_)
            resource_name = Developer.resource_display_name(resource)
            resource_url = Gitlab::UrlBuilder.build(resource)

            {
              resource_url: resource_url,
              resource_name: resource_name,
              triggered_by_username: params[:triggered_by_username].to_s,
              workplan_section: workplan_section(resource, resource_name),
              description_lines_section: description_lines_section(resource, resource_url)
            }
          end

          # @param workflow [Ai::DuoWorkflows::Workflow] the session that creates the merge request
          # @return [WorkItem, nil] the work item of the session, or nil for another event
          # @note A mention can ask for only a part of the work, so it closes nothing.
          def self.closing_work_item(workflow)
            workflow.work_item if CLOSING_TRIGGER_EVENTS.include?(workflow.trigger_event_type)
          end

          def self.workplan_section(resource, resource_name, only_to_implement: false)
            content = strip_workplan_tags(workplan_content(resource))
            return '' if content.blank?

            follow = follow_workplan(resource_name, only_to_implement)

            if content.length <= WORKPLAN_INLINE_MAX_LENGTH && escaped_bytesize(content) <= WORKPLAN_INLINE_MAX_BYTESIZE
              inline_workplan_section(content, resource_name, follow)
            elsif resource.project
              fetch_workplan_section(resource, resource_name, follow)
            else
              # The fetch query needs a project. Without one, the agent works from the details.
              ''
            end
          end

          def self.description_lines_section(resource, resource_url)
            lines = ["Closes #{resource_url}", *metadata_quick_actions(resource).values]

            <<~SECTION.chomp.prepend("\n\n")
              Ensure the merge request description has each line below exactly once, unchanged, at the start of its own line and outside any code block. If a template has a place for a line, put it there. Otherwise, add it at the end of the description:

              #{lines.join("\n")}
            SECTION
          end

          # The name of each kind of metadata, mapped to its quick action.
          def self.metadata_quick_actions(resource)
            lines = {
              'labels' => label_quick_action(resource),
              'milestone' => milestone_quick_action(resource.milestone)
            }

            lines.compact.each_with_object({}) do |(name, line), fitted|
              fitted[name] = line if [*fitted.values, line].join("\n").length <= METADATA_MAX_LENGTH
            end
          end

          # An archived label is never applied, so it is left out.
          def self.label_quick_action(resource)
            labels = resource.labels.reject(&:archived).sort_by(&:id)
            "/label #{labels.map { |label| label.to_reference(format: :id) }.join(' ')}" if labels.any?
          end

          def self.milestone_quick_action(milestone)
            return unless milestone
            return "/milestone #{Gitlab::UrlBuilder.build(milestone)}" if milestone.project_milestone?
            return if milestone.title.match?(UNNAMEABLE_TITLE)

            "/milestone #{milestone.to_reference(format: :name)}"
          end

          def self.inline_workplan_section(content, resource_name, follow)
            <<~SECTION.chomp.prepend("\n\n")
              The #{resource_name} has a workplan, included below. #{follow}

              <workplan>
              #{content}
              </workplan>
            SECTION
          end

          def self.fetch_workplan_section(resource, resource_name, follow)
            <<~SECTION.chomp.prepend("\n\n")
              The #{resource_name} has a workplan that is too large to include here. Read it before you write any code. The REST API does not return the workplan, so fetch it with this command:

              ```sh
              glab api graphql -f query='#{WORKPLAN_QUERY}' -f fullPath='#{resource.project.full_path}' -f iid='#{resource.iid}'
              ```

              #{follow}
            SECTION
          end

          def self.escaped_bytesize(content)
            ::Gitlab::Json.dump(::Gitlab::Json.dump(content)).bytesize
          end

          def self.follow_workplan(resource_name, only_to_implement)
            follow = only_to_implement ? "When the request is to implement the #{resource_name}, follow" : 'Follow'
            other_requests = ' For any other request, use the workplan only as context.' if only_to_implement

            "#{follow} the workplan as your implementation plan unless you find a good reason not to. " \
              "If you deviate from it, state each deviation and its reason in the merge request description. " \
              "The workplan does not replace the #{resource_name} itself: still read its description and " \
              "comments for the product context you need to make good decisions while you implement. " \
              "If the description and the workplan disagree, follow the workplan, because it is the result " \
              "of planning.#{other_requests}"
          end

          # Reads through the widget, as GraphQL does, so the goal holds no workplan that the UI
          # and the API hide: the widget applies the work item type, license and feature flag.
          def self.workplan_content(resource)
            work_item = resource.is_a?(::WorkItem) ? resource : ::WorkItem.find_by_id(resource.id)
            work_item&.get_widget(:agent_plan)&.content
          end

          # One pass, linear in the content. Each tag becomes a separator that WORKPLAN_TAG
          # cannot match, so the text around a tag cannot join into a new one:
          # <work<workplan>plan> becomes <work_plan>. A space would not work, because the
          # pattern allows whitespace inside a tag: <<workplan>workplan> would become
          # < workplan>.
          def self.strip_workplan_tags(text)
            text.to_s.gsub(WORKPLAN_TAG, '_')
          end

          private_class_method :description_lines_section, :metadata_quick_actions, :label_quick_action,
            :milestone_quick_action, :inline_workplan_section, :fetch_workplan_section,
            :escaped_bytesize, :follow_workplan, :workplan_content, :strip_workplan_tags
        end
      end
    end
  end
end
