# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Projects::Forks::Counter, feature_category: :source_code_management do
  include ProjectForksHelper

  describe '#count' do
    it 'returns 0 for a project with no forks' do
      project = build_stubbed(:project)

      expect(described_class.new(project).count).to eq(0)
    end

    it 'loads the counts of several projects in one batch, each with its own count' do
      projects = create_list(:project, 2)
      2.times { fork_project(projects.first) }
      fork_project(projects.second)

      expect(::Projects::BatchForksCountService).to receive(:new).once.with(match_array(projects)).and_call_original

      counts = projects.map { |project| described_class.new(project).count }

      expect(counts).to eq([2, 1])
    end
  end
end
