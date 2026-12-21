# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DuoWorkflows::ToolCallTargetResolver, feature_category: :duo_agent_platform do
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }

  subject(:resolver) { described_class.new }

  it 'reads the Duo Workflow Service argument names', :aggregate_failures do
    expect(resolver.containers('project_id' => project.id)).to eq([project])
    expect(resolver.containers('group_id' => group.full_path)).to eq([group])
    expect(resolver.containers('url' => Gitlab::Routing.url_helpers.project_url(project))).to eq([project])
  end

  it 'reads group and merge request URLs', :aggregate_failures do
    url_helpers = Gitlab::Routing.url_helpers

    expect(resolver.containers('url' => url_helpers.group_url(group))).to eq([group])
    expect(resolver.containers('url' => url_helpers.project_merge_request_url(project, non_existing_record_iid)))
      .to eq([project])
  end

  it 'refuses a list in url, project_id or group_id', :aggregate_failures do
    expect { resolver.containers('project_id' => [project.id]) }.to raise_error(ArgumentError)
    expect { resolver.containers('group_id' => [group.full_path]) }.to raise_error(ArgumentError)
    expect { resolver.containers('url' => [Gitlab::Routing.url_helpers.project_url(project)]) }
      .to raise_error(ArgumentError)
  end

  context 'with project_ids and group_ids lists' do
    let_it_be(:other_project) { create(:project) }
    let_it_be(:other_group) { create(:group) }

    it 'finds the listed projects and groups', :aggregate_failures do
      by_global_id = {
        'project_ids' => [project, other_project].map { |p| p.to_global_id.to_s },
        'group_ids' => [group, other_group].map { |g| g.to_global_id.to_s }
      }
      by_numeric_id = { 'project_ids' => [project.id, other_project.id.to_s], 'group_ids' => [group.id] }

      expect(resolver.containers(by_global_id)).to match_array([project, other_project, group, other_group])
      expect(resolver.containers(by_numeric_id)).to match_array([project, other_project, group])
      expect(resolver.containers('project_ids' => [project.to_global_id.to_s])).to eq([project])
    end

    it 'ignores a global ID of the wrong type', :aggregate_failures do
      expect(resolver.containers('project_ids' => [group.to_global_id.to_s])).to be_empty
      expect(resolver.containers('group_ids' => [project.to_global_id.to_s])).to be_empty
    end

    it 'returns the containers of the single and list arguments together' do
      arguments = { 'project_id' => project.id, 'project_ids' => [other_project.id] }

      expect(resolver.containers(arguments)).to match_array([project, other_project])
    end

    it 'refuses more identifiers than the limit' do
      ids = Array.new(described_class::MAX_IDENTIFIERS_PER_ARGUMENT + 1) { |i| i + 1 }

      expect { resolver.containers('project_ids' => ids) }
        .to raise_error(described_class::TooManyContainersError, /project_ids cannot name more than 100/)
    end

    it 'still refuses a list in the single-value arguments', :aggregate_failures do
      expect { resolver.containers('project_id' => [project.id], 'project_ids' => [project.id]) }
        .to raise_error(ArgumentError)
      expect { resolver.containers('group_id' => [group.id], 'group_ids' => [group.id]) }
        .to raise_error(ArgumentError)
    end
  end

  it 'finds nothing in arguments that name no container' do
    expect(resolver.containers('title' => 'A')).to be_empty
  end
end
