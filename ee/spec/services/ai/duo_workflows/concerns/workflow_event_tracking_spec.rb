# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DuoWorkflows::Concerns::WorkflowEventTracking, feature_category: :duo_agent_platform do
  using RSpec::Parameterized::TableSyntax

  let(:test_class) do
    Class.new do
      include Ai::DuoWorkflows::Concerns::WorkflowEventTracking

      public :track_workflow_event
    end
  end

  let(:instance) { test_class.new }

  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:user) { create(:user, :with_namespace) }

  describe '#track_workflow_event' do
    subject(:track_workflow_event) { instance.track_workflow_event('agent_platform_session_created', workflow) }

    context 'with a project-level workflow' do
      let_it_be(:workflow) { create(:duo_workflows_workflow, project: project, user: user) }

      it 'scopes the event to the project and its namespace' do
        expect { track_workflow_event }.to trigger_internal_events('agent_platform_session_created')
          .with(category: 'InternalEventTracking',
            user: user,
            project: project,
            namespace: project.namespace,
            additional_properties: {
              label: workflow.workflow_definition,
              value: workflow.id,
              property: workflow.environment
            }
          )
      end

      it 'adds additional properties to the event' do
        expect do
          instance.track_workflow_event('agent_platform_session_created', workflow,
            additional_properties: { mcp_client_name: 'claude-code' })
        end.to trigger_internal_events('agent_platform_session_created')
          .with(category: 'InternalEventTracking',
            user: user,
            project: project,
            namespace: project.namespace,
            additional_properties: {
              label: workflow.workflow_definition,
              value: workflow.id,
              property: workflow.environment,
              mcp_client_name: 'claude-code'
            }
          )
      end

      context 'when tracking agent_platform_session_resumed' do
        context 'for a pipeline workflow', :freeze_time do
          let(:pipeline_workflow) do
            create(:duo_workflows_workflow, project: project, user: user, environment: :web)
          end

          context 'with a previous workload' do
            let(:created_at) { 15.seconds.ago }
            let(:workload) { create(:ci_workload, project: project, created_at: created_at) }

            before do
              create(:duo_workflows_workload, workflow: pipeline_workflow, workload: workload, project: project)
            end

            it 'includes resume_duration_seconds in additional_properties' do
              expect do
                instance.track_workflow_event('agent_platform_session_resumed', pipeline_workflow)
              end.to trigger_internal_events('agent_platform_session_resumed')
                .with(category: 'InternalEventTracking',
                  user: user,
                  project: project,
                  namespace: project.namespace,
                  additional_properties: {
                    label: pipeline_workflow.workflow_definition,
                    value: pipeline_workflow.id,
                    property: pipeline_workflow.environment,
                    resume_duration_seconds: 15.0
                  }
                )
            end

            context 'when workload created_at is in the future' do
              let(:created_at) { 5.seconds.from_now }

              it 'clamps resume_duration_seconds to 0.0' do
                expect do
                  instance.track_workflow_event('agent_platform_session_resumed', pipeline_workflow)
                end.to trigger_internal_events('agent_platform_session_resumed')
                  .with(category: 'InternalEventTracking',
                    user: user,
                    project: project,
                    namespace: project.namespace,
                    additional_properties: {
                      label: pipeline_workflow.workflow_definition,
                      value: pipeline_workflow.id,
                      property: pipeline_workflow.environment,
                      resume_duration_seconds: 0.0
                    }
                  )
              end
            end
          end

          context 'when last_workload is nil' do
            it 'omits resume_duration_seconds from additional_properties' do
              expect do
                instance.track_workflow_event('agent_platform_session_resumed', pipeline_workflow)
              end.to trigger_internal_events('agent_platform_session_resumed')
                .with(category: 'InternalEventTracking',
                  user: user,
                  project: project,
                  namespace: project.namespace,
                  additional_properties: {
                    label: pipeline_workflow.workflow_definition,
                    value: pipeline_workflow.id,
                    property: pipeline_workflow.environment
                  }
                )
            end
          end

          context 'when an error is raised during duration lookup' do
            let(:error) { StandardError.new('database error') }

            before do
              allow(pipeline_workflow).to receive(:last_workload).and_raise(error)
            end

            it 'tracks the exception and omits resume_duration_seconds without raising' do
              expect(Gitlab::ErrorTracking).to receive(:track_exception)
                .with(error, workflow_id: pipeline_workflow.id)

              expect do
                instance.track_workflow_event('agent_platform_session_resumed', pipeline_workflow)
              end.to trigger_internal_events('agent_platform_session_resumed')
                .with(category: 'InternalEventTracking',
                  user: user,
                  project: project,
                  namespace: project.namespace,
                  additional_properties: {
                    label: pipeline_workflow.workflow_definition,
                    value: pipeline_workflow.id,
                    property: pipeline_workflow.environment
                  }
                )
            end
          end
        end

        context 'for a non-pipeline workflow' do
          let(:non_pipeline_workflow) do
            create(:duo_workflows_workflow, project: project, user: user, environment: :ide)
          end

          it 'omits resume_duration_seconds from additional_properties' do
            expect do
              instance.track_workflow_event('agent_platform_session_resumed', non_pipeline_workflow)
            end.to trigger_internal_events('agent_platform_session_resumed')
              .with(category: 'InternalEventTracking',
                user: user,
                project: project,
                namespace: project.namespace,
                additional_properties: {
                  label: non_pipeline_workflow.workflow_definition,
                  value: non_pipeline_workflow.id,
                  property: non_pipeline_workflow.environment
                }
              )
          end
        end
      end
    end

    context 'when tracking a CI-run agent_platform_session_started' do
      let_it_be(:item_consumer) { create(:ai_catalog_item_consumer, :for_flow, project: project) }
      let_it_be(:ci_workflow) do
        create(:duo_workflows_workflow, project: project, user: user, environment: :ambient, image: nil,
          ai_catalog_item: item_consumer.item)
      end

      let(:base_properties) do
        {
          label: ci_workflow.workflow_definition,
          value: ci_workflow.id,
          property: 'ambient',
          image_source: 'default',
          custom_setup_script: 'false',
          custom_network_policy: 'false'
        }
      end

      subject(:track_started) { instance.track_workflow_event('agent_platform_session_started', ci_workflow) }

      before do
        allow_next_instance_of(::Gitlab::DuoAgentPlatform::Config) do |config|
          allow(config).to receive_messages(default_image: nil, setup_script: nil, network_policy: nil)
        end
      end

      def expect_started_with(additional_properties)
        expect { track_started }.to trigger_internal_events('agent_platform_session_started')
          .with(category: 'InternalEventTracking', user: user, project: project, namespace: project.namespace,
            additional_properties: additional_properties)
      end

      where(:total, :masked, :total_bucket, :masked_bucket) do
        0  | 0  | '0'    | '0'
        1  | 1  | '1'    | '1'
        2  | 0  | '2-5'  | '0'
        5  | 5  | '2-5'  | '2-5'
        6  | 2  | '6-10' | '2-5'
        10 | 10 | '6-10' | '6-10'
        11 | 11 | '11_or_more' | '11_or_more'
        21 | 0  | '11_or_more' | '0'
      end

      with_them do
        it 'reports the bucketed flow variable counts' do
          allow_next_instance_of(::Ai::Catalog::FlowVariables) do |flow_variables|
            allow(flow_variables).to receive(:counts).and_return(total: total, masked: masked)
          end

          expect_started_with(base_properties.merge(
            flow_variables_count: total_bucket, flow_variables_masked_count: masked_bucket))
        end
      end

      where(:total, :masked) do
        0 | 0
        3 | 1
      end

      with_them do
        it 'increments the matching usage metrics', :clean_gitlab_redis_shared_state do
          allow_next_instance_of(::Ai::Catalog::FlowVariables) do |flow_variables|
            allow(flow_variables).to receive(:counts).and_return(total: total, masked: masked)
          end

          with_metrics = %w[
            counts.count_total_agent_platform_session_started_with_flow_variables
            redis_hll_counters.count_distinct_user_id_from_agent_platform_session_started_with_flow_variables
            redis_hll_counters.count_distinct_project_id_from_agent_platform_session_started_with_flow_variables
          ].flat_map { |key_path| %W[#{key_path}_monthly #{key_path}_weekly] }
          without_metrics = %w[
            counts.count_total_agent_platform_session_started_without_flow_variables_monthly
            counts.count_total_agent_platform_session_started_without_flow_variables_weekly
          ]
          incremented, not_incremented = total == 0 ? [without_metrics, with_metrics] : [with_metrics, without_metrics]

          expect { track_started }.to increment_usage_metrics(*incremented)
            .and not_increment_usage_metrics(*not_incremented)
        end
      end

      context 'with variables set on the flow' do
        before do
          create(:ai_catalog_item_consumer_variable, item_consumer: item_consumer,
            key: 'ACME_PROD_DB_PASSWORD', value: 's3cr3t-value')
          create(:ai_catalog_item_consumer_variable, :unmasked, item_consumer: item_consumer,
            key: 'ACME_REGION', value: 'eu west 1')
        end

        it 'counts them' do
          expect_started_with(base_properties.merge(flow_variables_count: '2-5', flow_variables_masked_count: '1'))
        end

        context 'when the flow runs only on GitLab-hosted runners' do
          before do
            allow(ci_workflow).to receive(:foundational_flow)
              .and_return(instance_double(::Ai::Catalog::FoundationalFlow, gitlab_hosted_runner_only: true))
          end

          it 'reports 0, because the job receives no variables' do
            expect_started_with(base_properties.merge(flow_variables_count: '0', flow_variables_masked_count: '0'))
          end
        end
      end

      context 'when the session does not run in CI' do
        let(:ide_workflow) do
          create(:duo_workflows_workflow, project: project, user: user, environment: :ide,
            ai_catalog_item: item_consumer.item)
        end

        it 'omits the flow variable properties' do
          expect { instance.track_workflow_event('agent_platform_session_started', ide_workflow) }
            .to trigger_internal_events('agent_platform_session_started')
            .with(category: 'InternalEventTracking', user: user, project: project, namespace: project.namespace,
              additional_properties: { label: ide_workflow.workflow_definition, value: ide_workflow.id,
                                       property: 'ide' })
        end
      end

      context 'when the feature flag is disabled' do
        before do
          stub_feature_flags(ai_catalog_flow_variables: false)
        end

        it 'omits the flow variable properties' do
          expect_started_with(base_properties)
        end
      end

      context 'when the count lookup fails' do
        let(:error) { StandardError.new('database error') }

        before do
          allow_next_instance_of(::Ai::Catalog::FlowVariables) do |flow_variables|
            allow(flow_variables).to receive(:counts).and_raise(error)
          end
        end

        it 'tracks the exception and omits the flow variable properties' do
          expect(Gitlab::ErrorTracking).to receive(:track_exception).with(error, workflow_id: ci_workflow.id)

          expect_started_with(base_properties)
        end
      end

      it 'omits the flow variable properties from other events' do
        expect { instance.track_workflow_event('agent_platform_session_stopped', ci_workflow) }
          .to trigger_internal_events('agent_platform_session_stopped')
          .with(category: 'InternalEventTracking', user: user, project: project, namespace: project.namespace,
            additional_properties: { label: ci_workflow.workflow_definition, value: ci_workflow.id,
                                     property: 'ambient' })
      end
    end

    context 'with a namespace-level workflow' do
      let_it_be(:subgroup) { create(:group, parent: group) }
      let_it_be(:workflow) { create(:duo_workflows_workflow, project: nil, namespace: subgroup, user: user) }

      %w[
        agent_platform_session_created
        agent_platform_session_started
        agent_platform_session_resumed
        agent_platform_session_stopped
        agent_platform_session_dropped
        agent_platform_session_finished
      ].each do |event_name|
        it "scopes #{event_name} to the workflow namespace" do
          expect { instance.track_workflow_event(event_name, workflow) }.to trigger_internal_events(event_name)
            .with(category: 'InternalEventTracking',
              user: user,
              project: nil,
              namespace: subgroup,
              additional_properties: {
                label: workflow.workflow_definition,
                value: workflow.id,
                property: workflow.environment
              }
            )
        end
      end

      it 'passes the workflow namespace to AiTracking' do
        expect(Gitlab::Tracking::AiTracking).to receive(:track_event)
          .with('agent_platform_session_created', hash_including(user: user, project: nil, namespace: subgroup))
          .and_call_original

        track_workflow_event
      end
    end
  end
end
