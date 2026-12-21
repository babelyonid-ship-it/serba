# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SecretsManagement::CiVariablesMigration::DuoSessions, :clean_gitlab_redis_shared_state,
  feature_category: :secrets_management do
  include ProjectForksHelper

  let_it_be(:project) { create(:project, :repository) }
  let_it_be(:run) { create(:secrets_manager_variable_migration_run, namespace: project.project_namespace) }
  let_it_be_with_reload(:workflow) { create(:duo_workflows_workflow, project: project) }

  let(:migrated) { [{ variable_key: 'API_KEY', secret_name: 'API_KEY' }] }
  let(:started) { ServiceResponse.success(payload: { workflow: workflow, branch: 'migrate-to-secrets-manager-1' }) }
  let(:not_started) { ServiceResponse.error(message: ['Not enabled'], reason: :flow_not_enabled) }

  subject(:sessions) { described_class.new(run) }

  it 'keeps the sessions in the order they started', :aggregate_failures do
    sessions.add(not_started, migrated: migrated, failed_keys: ['TOKEN'])
    sessions.add(started, migrated: migrated, failed_keys: [])

    expect(sessions.all).to match([
      a_hash_including(migrated: migrated, failed_keys: ['TOKEN'], workflow_id: nil, error: 'Not enabled',
        error_reason: 'flow_not_enabled'),
      a_hash_including(workflow_id: workflow.id, branch: 'migrate-to-secrets-manager-1', error: nil,
        error_reason: nil)
    ])
  end

  it 'replaces a session in its place, keeping its secrets and the other sessions' do
    sessions.add(not_started, migrated: migrated, failed_keys: ['TOKEN'])
    sessions.add(started, migrated: migrated, failed_keys: [])
    session_id, other_id = sessions.all.pluck(:session_id)

    sessions.replace(sessions.find(session_id), started)

    expect(sessions.all).to match([
      a_hash_including(session_id: session_id, failed_keys: ['TOKEN'], workflow_id: workflow.id, error: nil),
      a_hash_including(session_id: other_id, failed_keys: [])
    ])
  end

  it 'adds the status of each workflow and the merge request on its branch' do
    merge_request = create(:merge_request, source_project: project, source_branch: 'migrate-to-secrets-manager-1')
    sessions.add(started, migrated: migrated, failed_keys: [])

    expect(sessions.with_progress).to contain_exactly(
      a_hash_including(status: workflow.status, merge_request: merge_request))
  end

  it "ignores a fork's merge request from a branch of the same name" do
    create(:merge_request, source_project: fork_project(project, nil, repository: true), target_project: project,
      source_branch: 'migrate-to-secrets-manager-1')
    sessions.add(started, migrated: migrated, failed_keys: [])

    expect(sessions.with_progress).to contain_exactly(a_hash_including(merge_request: nil))
  end

  it 'runs no query when no session started' do
    sessions.add(not_started, migrated: migrated, failed_keys: [])

    expect { sessions.with_progress }.not_to make_queries
  end

  it 'loads the workflows and the merge requests of all sessions with one query each' do
    sessions.add(started, migrated: migrated, failed_keys: [])
    control = ActiveRecord::QueryRecorder.new { sessions.with_progress }

    %w[migrate-to-secrets-manager-2 migrate-to-secrets-manager-3].each do |branch|
      create(:merge_request, source_project: project, source_branch: branch)
      other = ServiceResponse.success(payload: { workflow: create(:duo_workflows_workflow, project: project),
                                                 branch: branch })
      sessions.add(other, migrated: migrated, failed_keys: [])
    end

    expect { sessions.with_progress }.not_to exceed_query_limit(control)
  end

  describe '#retryable?' do
    using RSpec::Parameterized::TableSyntax

    where(:status, :merge_request, :retryable) do
      :failed   | false | true
      :stopped  | false | true
      :running  | false | false
      :finished | false | true
      :finished | true  | false
      :idle     | false | true
      :idle     | true  | false
    end

    with_them do
      it 'starts again only a session that failed, was stopped, or ended without its merge request' do
        workflow.update_column(:status, Ai::DuoWorkflows::Workflow.state_machine.states[status].value)
        create(:merge_request, source_project: project, source_branch: 'migrate-to-secrets-manager-1') if merge_request
        sessions.add(started, migrated: migrated, failed_keys: [])

        expect(sessions.retryable?(sessions.all.first)).to be(retryable)
      end
    end

    it 'starts again a session that did not start' do
      sessions.add(not_started, migrated: migrated, failed_keys: [])

      expect(sessions.retryable?(sessions.all.first)).to be(true)
    end

    it 'does not start again a session whose workflow is gone' do
      sessions.add(started, migrated: migrated, failed_keys: [])
      Ai::DuoWorkflows::Workflow.id_in(workflow.id).delete_all

      expect(sessions.retryable?(sessions.all.first)).to be(false)
    end
  end
end
