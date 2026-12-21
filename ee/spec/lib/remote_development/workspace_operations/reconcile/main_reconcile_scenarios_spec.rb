# frozen_string_literal: true

require 'spec_helper'

# TODO: https://gitlab.com/gitlab-org/gitlab/-/issues/409784 - This spec is dense and cryptic. Make it better.
#       Many scenarios in doc/development/remote_development/reconciliation_logic.md are not yet implemented
#       (mostly ERROR/FAILURE; fixtures missing).
# noinspection RubyArgCount -- Rubymine detecting wrong types, it thinks some #create are from Minitest, not FactoryBot
RSpec.describe RemoteDevelopment::WorkspaceOperations::Reconcile::Main, 'Partial Update Scenarios', feature_category: :workspaces do
  include_context 'with remote development shared fixtures'

  let(:logger) { instance_double(::Logger) }
  let_it_be(:user) { create(:user) }

  let_it_be(:agent) { create(:ee_cluster_agent, :with_existing_workspaces_agent_config) }

  before do
    allow(logger).to receive(:debug)
  end

  # See doc/development/remote_development/reconciliation_logic.md for the scenarios. agent_actual_state_updates
  # entries are args for #create_workspace_agent_info_hash; response_expectations has one entry per agent update,
  # db_expectations one per initial state, user update and agent update.

  # rubocop:disable Layout/LineLength, Style/TrailingCommaInArrayLiteral -- We want it this way for ease of reading and editing
  where(:initial_db_state, :user_desired_state_update, :agent_actual_state_updates, :response_expectations, :db_expectations) do
    [
      #
      # desired: Running / actual: CreationRequested -> desired: Running / actual: Running
      [nil, :running, [nil, [:creation_requested, :starting, false], [:starting, :running, true]], [[true, false], [true, true], [true, true]], [[:running, :creation_requested], [:running, :creation_requested], [:running, :starting], [:running, :running]]],
      #
      # TODO: https://gitlab.com/gitlab-org/gitlab/-/issues/409784 - Fixtures not yet implemented for the Running/CreationRequested -> Failed|Error scenarios.
      #
      # desired: Running / actual: Running -> desired: Stopped / actual: Stopped
      [[:running, :running], :stopped, [nil, [:running, :stopping, true], [:stopping, :stopped, false]], [[true, true], [true, true], [true, true]], [[:running, :running], [:stopped, :running], [:stopped, :running], [:stopped, :stopping], [:stopped, :stopped]]],
      #
      # TODO: https://gitlab.com/gitlab-org/gitlab/-/issues/409784 - Fixtures not yet implemented for Running/Running -> Stopped/Failed|Error.
      # TODO: https://gitlab.com/gitlab-org/gitlab/-/issues/409784 - Fixtures not yet implemented for the Running -> Terminated scenario.
      # desired: Stopped / actual: Stopped -> desired: Running / actual: Running
      [[:stopped, :stopped], :running, [nil, [:stopped, :starting, false], [:starting, :running, true]], [[true, true], [true, true], [true, true]], [[:stopped, :stopped], [:running, :stopped], [:running, :stopped], [:running, :starting], [:running, :running]]],
      #
      # TODO: https://gitlab.com/gitlab-org/gitlab/-/issues/409784 - Fixtures not yet implemented for Running/Running -> Terminated/Failed|Error.
      #
      # desired: Stopped / actual: Stopped -> desired: Running / actual: Running
      [[:stopped, :stopped], :running, [nil, [:stopped, :starting, false], [:starting, :running, true]], [[true, true], [true, true], [true, true]], [[:stopped, :stopped], [:running, :stopped], [:running, :stopped], [:running, :starting], [:running, :running]]],
      #
      # TODO: https://gitlab.com/gitlab-org/gitlab/-/issues/409784 - Fixtures not yet implemented for the remaining Failed/Error scenarios, nor for agent
      #       updates combined with user updates, nor for Stopped -> Terminated.
      # Restarting a workspace
      [[:running, :running], :restart_requested, [nil, [:running, :stopping, true], [:stopping, :stopped, false], [:stopped, :starting, false], [:starting, :running, true]], [[true, true], [true, true], [true, true], [true, true], [true, true]], [[:running, :running], [:restart_requested, :running], [:restart_requested, :running], [:restart_requested, :stopping], [:running, :stopped], [:running, :starting], [:running, :running]]],
      #
      # No update for workspace from agentk or from user
      #
    ]
  end
  # rubocop:enable Layout/LineLength, Style/TrailingCommaInArrayLiteral

  with_them do
    it 'behaves as expected', :unlimited_max_formatted_output_length do
      expect(logger).not_to receive(:warn)
      expect(logger).not_to receive(:error)

      expected_db_expectations_length =
        (initial_db_state ? 1 : 0) + (user_desired_state_update ? 1 : 0) + agent_actual_state_updates.length
      expect(db_expectations.length).to eq(expected_db_expectations_length)

      workspace = nil
      db_expectation_index = 0
      initial_resource_version = '1'

      # Handle initial db state, if necessary
      if initial_db_state
        workspace = create(
          :workspace,
          agent: agent,
          desired_state: initial_db_state[0].to_s.camelize,
          actual_state: initial_db_state[1].to_s.camelize,
          deployment_resource_version: initial_resource_version
        )

        # assert on the workspace state in the db after initial creation
        expect(workspace.slice(:desired_state, :actual_state).values)
          .to eq(db_expectations[db_expectation_index].map(&:to_s).map(&:camelize))
        db_expectation_index += 1
      end

      # handle user desired state update, if necessary
      # noinspection RubyResolve - https://handbook.gitlab.com/handbook/tools-and-tips/editors-and-ides/jetbrains-ides/tracked-jetbrains-issues/#ruby-31544
      if user_desired_state_update
        if workspace
          workspace.update!(desired_state: user_desired_state_update.to_s.camelize)
        else
          workspace = create(:workspace, :unprovisioned, agent: agent)
        end

        # assert on the workspace state in the db after user desired state update
        expect(workspace.slice(:desired_state, :actual_state).values)
          .to eq(db_expectations[db_expectation_index].map(&:to_s).map(&:camelize))
        db_expectation_index += 1
      end

      raise 'Must have workspace by now, either from initial_db_state or user_desired_state_update' unless workspace

      # Handle agent updates
      agent_actual_state_updates.each_with_index do |actual_state_update_fixture_args, response_expectations_index|
        update_type = RemoteDevelopment::WorkspaceOperations::Reconcile::UpdateTypes::PARTIAL
        deployment_resource_version_from_agent ||= initial_resource_version

        workspace_agent_infos =
          if actual_state_update_fixture_args
            previous_actual_state = actual_state_update_fixture_args[0].to_s.camelize
            current_actual_state = actual_state_update_fixture_args[1].to_s.camelize
            workspace_exists = actual_state_update_fixture_args[2]
            deployment_resource_version_from_agent = (deployment_resource_version_from_agent.to_i + 1).to_s
            [
              create_workspace_agent_info_hash(
                workspace: workspace,
                current_actual_state: current_actual_state,
                previous_actual_state: previous_actual_state,
                workspace_exists: workspace_exists,
                resource_version: deployment_resource_version_from_agent
              )
            ]
          else
            []
          end

        response = described_class.main(
          agent: workspace.agent,
          original_params: {
            "workspace_agent_infos" => workspace_agent_infos,
            "update_type" => update_type
          },
          settings: {
            full_reconciliation_interval_seconds: 3600,
            partial_reconciliation_interval_seconds: 10
          },
          logger: logger
        )

        expect(response[:message]).to be_nil # assert there is not an error, if there is this will display the message
        workspace_rails_infos = response.fetch(:payload).fetch(:workspace_rails_infos)

        # assert on the rails_info response to the agent
        expect(workspace_rails_infos.size).to eq(1)
        response_expectation = response_expectations[response_expectations_index]
        # assert on the config_to_apply presence
        expected_config_to_apply_present = response_expectation[0]
        expect(workspace_rails_infos[0].fetch(:config_to_apply).present?).to eq(expected_config_to_apply_present)
        # assert on the deployment_resource_version presence/value
        expected_deployment_resource_version =
          response_expectation[1] ? deployment_resource_version_from_agent : nil
        deployment_resource_version = workspace_rails_infos[0].fetch(:deployment_resource_version)
        expect(deployment_resource_version).to eq(expected_deployment_resource_version)

        # assert on the workspace state in the db after processing the agent update
        expect(workspace.reload.slice(:desired_state, :actual_state).values)
          .to eq(db_expectations[db_expectation_index].map(&:to_s).map(&:camelize))
        db_expectation_index += 1

        settings = response.fetch(:payload).fetch(:settings)
        expect(settings.fetch(:full_reconciliation_interval_seconds)).to eq 3600
      end
    end
  end
end
