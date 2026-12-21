# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Projects::Forks::Lineage, feature_category: :source_code_management do
  include ProjectForksHelper

  let_it_be_with_reload(:project) { create(:project) }
  let(:forked_project) { fork_project(project) }

  describe '#forked_from?' do
    let(:fork_of_fork) { fork_project(forked_project) }

    it 'is true for the project the fork was created from' do
      expect(described_class.new(fork_of_fork).forked_from?(forked_project)).to be(true)
    end

    it 'is false for a project further up the fork network' do
      expect(described_class.new(fork_of_fork).forked_from?(project)).to be(false)
    end

    it 'is false for the root project of the fork network' do
      forked_project

      expect(described_class.new(project.reload).forked_from?(forked_project)).to be(false)
    end

    it 'is falsey for a project that is not a fork' do
      expect(described_class.new(create(:project)).forked_from?(project)).to be_falsey
    end

    it 'is true for nil when the source project of the fork was deleted' do
      forked_project.fork_network_member.update!(forked_from_project: nil)

      expect(described_class.new(forked_project.reload).forked_from?(nil)).to be(true)
    end
  end

  describe '#fork_source' do
    let(:fork_of_fork) { fork_project(forked_project) }

    it 'returns the project the fork was created from' do
      expect(described_class.new(fork_of_fork).fork_source).to eq(forked_project)
    end

    it 'returns the root of the fork network when the direct source was deleted' do
      fork_of_fork
      forked_project.destroy!

      expect(described_class.new(fork_of_fork.reload).fork_source).to eq(project)
    end

    it 'returns nil for the root of the fork network' do
      forked_project

      expect(described_class.new(project.reload).fork_source).to be_nil
    end

    it 'returns nil for a project that is not a fork' do
      expect(described_class.new(create(:project)).fork_source).to be_nil
    end
  end

  describe '#same_network_as?' do
    it 'is true for the root project and a direct fork', :aggregate_failures do
      expect(described_class.new(forked_project).same_network_as?(project.reload)).to be(true)
      expect(described_class.new(project.reload).same_network_as?(forked_project)).to be(true)
    end

    it 'is true for a fork of a fork and sibling forks', :aggregate_failures do
      expect(described_class.new(fork_project(forked_project)).same_network_as?(project.reload)).to be(true)
      expect(described_class.new(fork_project(project)).same_network_as?(forked_project)).to be(true)
    end

    it 'is false for a project outside the network' do
      expect(described_class.new(forked_project).same_network_as?(create(:project))).to be(false)
    end

    it 'is false for a project in a different fork network' do
      other_network_fork = fork_project(create(:project))

      expect(described_class.new(forked_project).same_network_as?(other_network_fork)).to be(false)
    end

    it 'is false for a project that is not in any fork network' do
      expect(described_class.new(create(:project)).same_network_as?(project)).to be(false)
    end
  end
end
