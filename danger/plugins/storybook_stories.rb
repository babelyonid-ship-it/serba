# frozen_string_literal: true

require_relative '../../tooling/danger/storybook_stories'

module Danger
  class StorybookStories < ::Danger::Plugin
    include Tooling::Danger::StorybookStories
  end
end
