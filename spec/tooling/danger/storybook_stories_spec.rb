# frozen_string_literal: true

require 'fast_spec_helper'
require 'gitlab/dangerfiles/spec_helper'
require_relative '../../../danger/plugins/storybook_stories'

RSpec.describe Tooling::Danger::StorybookStories, feature_category: :tooling do
  include_context "with dangerfile"

  subject(:storybook_stories) { fake_danger.new(helper: fake_helper) }

  let(:fake_danger) { DangerSpecHelper.fake_danger.include(described_class) }

  let(:component) { 'app/assets/javascripts/foo/components/bar.vue' }
  let(:story) { 'app/assets/javascripts/foo/components/bar.stories.js' }
  let(:modified_files) { [component] }
  let(:all_changed_files) { modified_files }
  let(:existing_files) { [story] }

  before do
    allow(fake_helper).to receive_messages(modified_files: modified_files, all_changed_files: all_changed_files)
    allow(File).to receive(:exist?).and_call_original
    allow(File).to receive(:exist?).with(a_string_ending_with('.stories.js')) do |path|
      existing_files.include?(path)
    end
  end

  describe '#check' do
    subject(:check) { storybook_stories.check }

    shared_examples 'does not warn' do
      it 'does not warn' do
        expect(storybook_stories).not_to receive(:warn)
        expect(storybook_stories).not_to receive(:markdown)

        check
      end
    end

    context 'when a component with a story changes but its story does not' do
      it 'warns and lists the component with its story' do
        expect(storybook_stories).to receive(:warn).with(described_class::WARNING_MESSAGE)
        expect(storybook_stories).to receive(:markdown).with(a_string_including("* `#{component}` (`#{story}`)"))

        check
      end
    end

    context 'when the story changes too' do
      let(:all_changed_files) { [component, story] }

      it_behaves_like 'does not warn'
    end

    context 'when the component has no story' do
      let(:existing_files) { [] }

      it_behaves_like 'does not warn'
    end

    context 'when a new component is added next to an existing story' do
      let(:modified_files) { [] }
      let(:all_changed_files) { [component] }

      it_behaves_like 'does not warn'
    end

    context 'when a non-Vue file next to a story changes' do
      let(:modified_files) { ['app/assets/javascripts/foo/components/bar.js'] }
      let(:existing_files) { ['app/assets/javascripts/foo/components/bar.js.stories.js'] }

      it_behaves_like 'does not warn'
    end

    context 'when several components change' do
      let(:other_component) { 'ee/app/assets/javascripts/baz/qux.vue' }
      let(:other_story) { 'ee/app/assets/javascripts/baz/qux.stories.js' }
      let(:modified_files) { [component, other_component] }
      let(:existing_files) { [story, other_story] }

      it 'lists every component whose story did not change' do
        expect(storybook_stories).to receive(:warn).once
        expect(storybook_stories).to receive(:markdown)
          .with(a_string_including("`#{component}`").and(a_string_including("`#{other_component}`")))

        check
      end
    end
  end
end
