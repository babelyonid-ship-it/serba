# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DuoWorkflows::RetryQueuedMessagesService, feature_category: :duo_agent_platform do
  include Ai::Catalog::TestHelpers

  describe '#execute' do
    let_it_be(:project) { create(:project) }
    let(:flow) { create(:ai_catalog_flow, project: project) }
    let(:flow_version) { create(:ai_catalog_flow_version, item: flow) }
    let(:consumer) { create(:ai_catalog_item_consumer, item: flow, project: project) }
    let(:workflow) do
      create(:duo_workflows_workflow, :idle, project: project, ai_catalog_item_version: flow_version)
    end

    let(:session) { workflow }
    let(:run_service) { instance_double(Ai::DuoWorkflows::ExecuteRunService, execute: ServiceResponse.success) }

    subject(:result) { described_class.new(session).execute }

    before do
      stub_ability(session.user, session, send_duo_workflow_message: true)
      stub_ability(session.user, consumer, execute_ai_catalog_item: true)
      allow_next_instance_of(::Ai::Catalog::ItemConsumersFinder) do |finder|
        allow(finder).to receive(:execute).and_return([consumer])
      end
      allow(Ai::DuoWorkflows::ExecuteRunService).to receive(:new).and_return(run_service)
      allow(Gitlab::AppLogger).to receive(:info)
    end

    def workload_at(time)
      create(:duo_workflows_workload, workflow: session, project: project,
        workload: create(:ci_workload, project: project, created_at: time))
    end

    def queue_message(text, **attributes)
      session.events.create!(event_type: :mailbox_message, event_status: :queued, message: text, **attributes)
    end

    shared_examples 'starts no turn' do |reason|
      it "starts no turn and says #{reason}", :aggregate_failures do
        expect(result).to be_error
        expect(result.reason).to eq(reason)
        expect(Ai::DuoWorkflows::ExecuteRunService).not_to have_received(:new)
      end
    end

    shared_examples 'logs the refusal' do |reason|
      it "logs that the messages stay queued because of #{reason}" do
        result

        expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
          'class_name' => described_class.name,
          'message' => 'duo_workflow_queued_message_run_refused',
          ::Labkit::Fields::DUO_WORKFLOW_ID => session.id,
          ::Labkit::Fields::GL_ORGANIZATION_ID => project.organization_id,
          'reason' => reason
        ))
      end
    end

    context 'when no mailbox message is queued' do
      it_behaves_like 'starts no turn', :not_due
    end

    context 'when a mailbox message is queued' do
      let!(:message) { queue_message('Also the docs') }

      it 'starts one turn for the queued messages', :aggregate_failures do
        expect(result).to be_success
        expect(Ai::DuoWorkflows::ExecuteRunService).to have_received(:new).with(session, event: { type: :pending })
      end

      it 'starts the turn when only the job of its own turn ran since it was written' do
        workload_at(message.created_at + 1.second)

        expect(result).to be_success
      end

      context 'when its automatic run had a job too' do
        before do
          workload_at(message.created_at + 1.second)
          workload_at(message.created_at + 2.seconds)
        end

        it_behaves_like 'starts no turn', :not_due
      end

      it 'counts from the newest message, so a new message gets its own run' do
        workload_at(message.created_at + 1.second)
        workload_at(message.created_at + 2.seconds)
        newer = queue_message('And the tests', created_at: message.created_at + 3.seconds)
        workload_at(newer.created_at + 1.second)

        expect(result).to be_success
      end

      it "looks the consumer up for the session's project and flow, as the user" do
        expect(::Ai::Catalog::ItemConsumersFinder).to receive(:new)
          .with(session.user, params: { project_id: project.id, item_id: flow.id }).and_call_original

        result
      end

      context 'when duo_workflow_mailbox_messages is off' do
        before do
          stub_feature_flags(duo_workflow_mailbox_messages: false)
        end

        it_behaves_like 'starts no turn', :flag_off
      end

      context 'when the user may no longer send to the session' do
        before do
          stub_ability(session.user, session, send_duo_workflow_message: false)
        end

        it_behaves_like 'starts no turn', :not_allowed
        it_behaves_like 'logs the refusal', :not_allowed
      end

      context 'when the project has no consumer of the flow any more' do
        before do
          allow_next_instance_of(::Ai::Catalog::ItemConsumersFinder) do |finder|
            allow(finder).to receive(:execute).and_return([])
          end
        end

        it_behaves_like 'starts no turn', :not_allowed
      end

      context 'when the user may no longer run the flow, such as when the catalog settings block it now' do
        before do
          stub_ability(session.user, consumer, execute_ai_catalog_item: false)
        end

        it_behaves_like 'starts no turn', :not_allowed
      end

      context 'when the session has no catalog item' do
        let(:session) { create(:duo_workflows_workflow, :idle, project: project) }

        it_behaves_like 'starts no turn', :not_allowed
      end

      context 'when the turn could not start' do
        let(:run_service) do
          instance_double(Ai::DuoWorkflows::ExecuteRunService,
            execute: ServiceResponse.error(message: 'busy', reason: :turn_in_progress))
        end

        it 'returns the refusal' do
          expect(result.reason).to eq(:turn_in_progress)
        end

        it_behaves_like 'logs the refusal', :turn_in_progress
      end
    end
  end

  describe '#execute for a catalog session, with the consumer lookup and the settings read for real' do
    let_it_be(:user) { create(:user) }
    let_it_be(:group) do
      create(:group).tap { |group| group.namespace_settings.update!(duo_custom_flows_enabled: true) }
    end

    let_it_be(:group_project) { create(:project, group: group) }
    let(:flow) { create(:ai_catalog_flow, project: group_project) }
    let(:flow_version) { create(:ai_catalog_flow_version, item: flow) }
    let!(:consumer) { create(:ai_catalog_item_consumer, item: flow, project: group_project) }
    let(:session) do
      create(:duo_workflows_workflow, :idle, project: group_project, user: user,
        ai_catalog_item_version: flow_version)
    end

    let(:run_service) { instance_double(Ai::DuoWorkflows::ExecuteRunService, execute: ServiceResponse.success) }

    before_all do
      group_project.add_developer(user)
    end

    before do
      enable_ai_catalog
      stub_ability(user, session, send_duo_workflow_message: true)
      stub_ability(user, consumer, execute_ai_catalog_item: true)
      allow(Ai::DuoWorkflows::ExecuteRunService).to receive(:new).and_return(run_service)
      session.events.create!(event_type: :mailbox_message, event_status: :queued, message: 'Also the docs')
    end

    it "finds the project's consumer of the flow and starts the turn" do
      expect(described_class.new(session).execute).to be_success
    end
  end
end
