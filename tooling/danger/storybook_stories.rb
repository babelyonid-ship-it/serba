# frozen_string_literal: true

module Tooling
  module Danger
    module StorybookStories
      STORYBOOK_DOCS_URL = 'https://docs.gitlab.com/development/fe_guide/storybook/'
      WARNING_MESSAGE = 'This merge request changed Vue components that have Storybook stories, ' \
        'but not the stories.'

      def check
        components = components_with_unchanged_stories
        return if components.empty?

        warn WARNING_MESSAGE

        markdown(<<~MARKDOWN)
          ## Storybook stories

          These components have a story that this merge request doesn't change. If the change affects
          a component's props, slots, events or rendering, please [update its stories](#{STORYBOOK_DOCS_URL}):

          #{components.map { |component, story| "* `#{component}` (`#{story}`)" }.join("\n")}
        MARKDOWN
      end

      private

      def components_with_unchanged_stories
        changed_files = helper.all_changed_files

        helper.modified_files.filter_map do |file|
          next unless file.end_with?('.vue')

          story = "#{file.delete_suffix('.vue')}.stories.js"
          [file, story] if File.exist?(story) && !changed_files.include?(story)
        end
      end
    end
  end
end
