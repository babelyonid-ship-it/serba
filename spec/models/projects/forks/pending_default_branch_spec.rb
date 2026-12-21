# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Projects::Forks::PendingDefaultBranch, feature_category: :source_code_management do
  using RSpec::Parameterized::TableSyntax

  describe '#branch_name' do
    subject(:branch_name) { described_class.new(project).branch_name }

    let_it_be(:source_group) do
      create(:group).tap { |group| group.namespace_settings.update!(default_branch_name: 'main') }
    end

    let_it_be(:source) { create(:project, :small_repo, group: source_group) }
    let_it_be(:fork_network) { create(:fork_network, root_project: source) }
    let_it_be_with_refind(:project) { create(:project, :import_scheduled) }

    before_all do
      create(:fork_network_member, project: project, fork_network: fork_network)
    end

    where(:status, :data, :expected_branch) do
      'scheduled' | { fork_branch: nil }           | 'main'
      'scheduled' | { fork_branch: '' }            | 'main'
      'started'   | { fork_branch: 'feature' }     | 'feature'
      'finished'  | { fork_branch: 'feature' }     | nil
      'scheduled' | nil                            | nil
      'scheduled' | { 'some_importer_key' => 'x' } | nil
    end

    with_them do
      before do
        project.import_state.update!(status: status)
        project.create_import_data(data: data) if data
      end

      it 'returns the branch only for a pending fork' do
        expect(branch_name).to eq(expected_branch)
      end
    end

    context 'when the fork repository already has content' do
      let_it_be_with_refind(:filled_fork) { create(:project, :small_repo, :import_started) }

      subject(:branch_name) { described_class.new(filled_fork).branch_name }

      before_all do
        create(:fork_network_member, project: filled_fork, fork_network: fork_network)
        filled_fork.create_import_data(data: { fork_branch: 'feature' })
      end

      it 'returns nil without reading the import status', :aggregate_failures do
        expect(filled_fork).not_to receive(:import_status)

        expect(branch_name).to be_nil
      end
    end

    context 'when the source project no longer exists' do
      before do
        project.fork_network_member.update!(forked_from_project: nil)
        project.create_import_data(data: { fork_branch: nil })
      end

      it 'returns nil' do
        expect(branch_name).to be_nil
      end
    end

    context 'when the source repository is empty' do
      let_it_be(:empty_source_group) do
        create(:group).tap { |group| group.namespace_settings.update!(default_branch_name: 'source-pref') }
      end

      let_it_be(:empty_source) { create(:project, :empty_repo, group: empty_source_group) }
      let_it_be(:empty_fork_network) { create(:fork_network, root_project: empty_source) }

      before do
        project.fork_network_member.update!(fork_network: empty_fork_network, forked_from_project: empty_source)
        project.create_import_data(data: { fork_branch: nil })
      end

      it 'returns nil' do
        expect(branch_name).to be_nil
      end
    end
  end
end
