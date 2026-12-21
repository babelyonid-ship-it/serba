# frozen_string_literal: true

require 'fast_spec_helper'
require 'gitlab/dangerfiles/spec_helper'

require_relative '../../../tooling/danger/not_null_column_suggestion'
require_relative '../../../tooling/danger/project_helper'

RSpec.describe Tooling::Danger::NotNullColumnSuggestion, feature_category: :tooling do
  include_context "with dangerfile"

  let(:fake_danger) { DangerSpecHelper.fake_danger }
  let(:fake_project_helper) { instance_double(Tooling::Danger::ProjectHelper, file_lines: file_lines) }
  let(:filename) { 'db/migrate/20260000000000_add_priority_to_projects.rb' }
  let(:file_lines) { changed_lines.map { |line| line.delete_prefix('+') } }

  let(:changed_lines) { [] }

  subject(:suggestion) { fake_danger.new(helper: fake_helper) }

  before do
    allow(suggestion).to receive(:project_helper).and_return(fake_project_helper)
    allow(suggestion.helper).to receive(:changed_lines).with(filename).and_return(changed_lines)

    suggestion.define_singleton_method(:add_suggestions_for) do |filename|
      Tooling::Danger::NotNullColumnSuggestion.new(filename, context: self).suggest
    end
  end

  context 'when the cop is disabled' do
    let(:changed_lines) { ["+# rubocop:disable Rails/NotNullColumn"] }

    it 'adds a suggestion comment' do
      expect(suggestion).to receive(:markdown).with(
        a_string_including('Rails/NotNullColumn'),
        hash_including(file: filename)
      )

      suggestion.add_suggestions_for(filename)
    end
  end

  context 'when the cop is disabled with a reason' do
    let(:changed_lines) do
      ["+    add_column :projects, :priority, :integer, null: false # rubocop:disable Rails/NotNullColumn -- the table is empty"]
    end

    it 'adds a suggestion comment' do
      expect(suggestion).to receive(:markdown).with(
        a_string_including('Rails/NotNullColumn'),
        hash_including(file: filename)
      )

      suggestion.add_suggestions_for(filename)
    end
  end

  context 'when the cop is marked as todo' do
    let(:changed_lines) { ["+# rubocop:todo Rails/NotNullColumn -- https://gitlab.com/gitlab-org/gitlab/-/issues/1"] }

    it 'adds a suggestion comment' do
      expect(suggestion).to receive(:markdown).with(
        a_string_including('Rails/NotNullColumn'),
        hash_including(file: filename)
      )

      suggestion.add_suggestions_for(filename)
    end
  end

  context 'when the cop is disabled together with other cops' do
    let(:changed_lines) { ["+# rubocop:disable Rails/Date, Rails/NotNullColumn -- the table is empty"] }

    it 'adds a suggestion comment' do
      expect(suggestion).to receive(:markdown).with(
        a_string_including('Rails/NotNullColumn'),
        hash_including(file: filename)
      )

      suggestion.add_suggestions_for(filename)
    end
  end

  context 'when another cop is disabled' do
    let(:changed_lines) { ["+# rubocop:disable Rails/Date -- the column is a date"] }

    it 'does not add a suggestion comment' do
      expect(suggestion).not_to receive(:markdown)

      suggestion.add_suggestions_for(filename)
    end
  end

  context 'when no rubocop directive is added' do
    let(:changed_lines) { ["+    add_column :projects, :priority, :integer, null: false, default: 0"] }

    it 'does not add a suggestion comment' do
      expect(suggestion).not_to receive(:markdown)

      suggestion.add_suggestions_for(filename)
    end
  end
end
