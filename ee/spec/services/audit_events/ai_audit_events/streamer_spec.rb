# frozen_string_literal: true

require 'spec_helper'

RSpec.describe AuditEvents::AiAuditEvents::Streamer, feature_category: :audit_events do
  let_it_be_with_reload(:group) { create(:group) }
  let_it_be_with_reload(:project) { create(:project, group: group) }
  let(:ai_audit_event) { build(:audit_events_ai_audit_event, target_project: project) }
  let(:ai_audit_events) { [ai_audit_event] }
  let(:sources) { ai_audit_events.map { :gitlab_duo } }

  def entries_for(events, sources)
    events.zip(sources).map do |event, source|
      container = event.project_id ? ::Project.find_by_id(event.project_id) : ::Namespace.find_by_id(event.namespace_id)

      described_class::Entry.new(audit_event: event, container: container, source: source)
    end
  end

  describe '.stream' do
    subject(:stream) { described_class.stream(entries_for(ai_audit_events, sources)) }

    before do
      stub_licensed_features(external_audit_events: true)
      project.project_setting.update!(ai_governance_enabled: true)
    end

    context 'when the instance setting is disabled (default)' do
      before do
        create(:audit_events_group_external_streaming_destination, group: group)
      end

      it 'does not enqueue the streaming worker' do
        expect(::AuditEvents::AiAuditEventStreamingWorker).not_to receive(:perform_async)

        stream
      end
    end

    context 'when the instance setting is enabled' do
      before do
        ::Ai::Setting.for_organization(project.organization).update!(ai_audit_events_streaming_enabled: true)
      end

      context 'when there are no streaming destinations' do
        it 'does not enqueue the streaming worker' do
          expect(::AuditEvents::AiAuditEventStreamingWorker).not_to receive(:perform_async)

          stream
        end
      end

      context 'when the group has a streaming destination' do
        let!(:destination) { create(:audit_events_group_external_streaming_destination, group: group) }

        it 'enqueues the worker with the streaming JSON payload' do
          expect(::AuditEvents::AiAuditEventStreamingWorker)
            .to receive(:perform_async).with(ai_audit_event.streaming_json)

          stream
        end

        context 'when the destination only allows another event type' do
          before do
            create(:audit_events_group_event_type_filters,
              external_streaming_destination: destination, audit_event_type: 'ai_tool_invoked')
          end

          it 'does not enqueue the streaming worker' do
            expect(::AuditEvents::AiAuditEventStreamingWorker).not_to receive(:perform_async)

            stream
          end
        end

        context 'when the external_audit_events feature is not available' do
          before do
            stub_licensed_features(external_audit_events: false)
          end

          it 'does not enqueue the streaming worker' do
            expect(::AuditEvents::AiAuditEventStreamingWorker).not_to receive(:perform_async)

            stream
          end
        end

        context 'with a batch of events' do
          let(:ai_audit_events) do
            [
              ai_audit_event,
              build(:audit_events_ai_audit_event, target_project: project),
              build(:audit_events_ai_audit_event, target_project: project, event_name: 'ai_tool_invoked')
            ]
          end

          it 'enqueues one job per event' do
            expect(::AuditEvents::AiAuditEventStreamingWorker).to receive(:perform_async).exactly(3).times

            stream
          end

          it 'checks the destinations once per event name' do
            expect(::AuditEvents::ExternalDestinationStreamer).to receive(:new).twice.and_call_original

            stream
          end

          it 'reads the streaming setting once' do
            expect(::Ai::Setting).to receive(:for_organization_read_only).once.and_call_original

            stream
          end
        end

        context 'with a batch spanning two projects' do
          let_it_be(:other_group) { create(:group) }
          let_it_be(:other_project) { create(:project, group: other_group) }
          let(:other_event) { build(:audit_events_ai_audit_event, target_project: other_project) }
          let(:ai_audit_events) { [ai_audit_event, other_event] }

          before do
            other_project.project_setting.update!(ai_governance_enabled: true)
          end

          it 'only enqueues events whose top-level group has a destination' do
            expect(::AuditEvents::AiAuditEventStreamingWorker)
              .to receive(:perform_async).with(ai_audit_event.streaming_json)
            expect(::AuditEvents::AiAuditEventStreamingWorker)
              .not_to receive(:perform_async).with(other_event.streaming_json)

            stream
          end
        end

        context 'with a namespace-scoped event' do
          let(:ai_audit_event) do
            build(:audit_events_ai_audit_event, target_project: project, project_id: nil, namespace_id: group.id)
          end

          before do
            group.namespace_settings.update!(ai_governance_enabled: true)
          end

          it 'enqueues the worker with the streaming JSON payload' do
            expect(::AuditEvents::AiAuditEventStreamingWorker)
              .to receive(:perform_async).with(ai_audit_event.streaming_json)

            stream
          end
        end

        context 'with events from each source' do
          let(:dap_event) { build(:audit_events_ai_audit_event, target_project: project) }
          let(:glab_event) { build(:audit_events_ai_audit_event, target_project: project) }
          let(:compliance_api_event) { build(:audit_events_ai_audit_event, target_project: project) }
          let(:mcp_event) { build(:audit_events_ai_audit_event, target_project: project) }
          let(:ai_audit_events) { [dap_event, glab_event, compliance_api_event, mcp_event] }
          let(:sources) { %w[gitlab_duo claude_code_glab claude_code_compliance_api mcp] }

          before do
            project.project_setting.update!(
              ::Ai::Governance::SubSettings::SETTINGS.index_with(false).merge(ai_governance_enabled: true)
            )
            allow(::AuditEvents::AiAuditEventStreamingWorker).to receive(:perform_async)
          end

          it 'streams DAP and MCP events with every sub-setting off, but not external agent events',
            :aggregate_failures do
            stream

            expect(::AuditEvents::AiAuditEventStreamingWorker)
              .to have_received(:perform_async).with(dap_event.streaming_json)
            expect(::AuditEvents::AiAuditEventStreamingWorker)
              .to have_received(:perform_async).with(mcp_event.streaming_json)
            expect(::AuditEvents::AiAuditEventStreamingWorker).to have_received(:perform_async).twice
          end

          context 'when the external agents setting is on' do
            before do
              project.project_setting.update!(ai_governance_external_agents_dashboard_enabled: true)
            end

            it 'streams every event' do
              stream

              expect(::AuditEvents::AiAuditEventStreamingWorker).to have_received(:perform_async).exactly(4).times
            end
          end

          context 'when AI Governance is off' do
            before do
              project.project_setting.update!(
                ::Ai::Governance::SubSettings::SETTINGS.index_with(true).merge(ai_governance_enabled: false)
              )
            end

            it 'does not stream any event' do
              stream

              expect(::AuditEvents::AiAuditEventStreamingWorker).not_to have_received(:perform_async)
            end
          end

          context 'when the ai_governance_session_gate feature flag is disabled' do
            before do
              stub_feature_flags(ai_governance_session_gate: false)
              project.project_setting.update!(ai_governance_enabled: false)
            end

            it 'streams every event' do
              stream

              expect(::AuditEvents::AiAuditEventStreamingWorker).to have_received(:perform_async).exactly(4).times
            end
          end

          it 'does not run more queries for a larger batch' do
            control_entries = entries_for(ai_audit_events, sources)
            control = ActiveRecord::QueryRecorder.new(skip_cached: false) do
              described_class.stream(control_entries)
            end

            more_events = build_list(:audit_events_ai_audit_event, sources.size, target_project: project)
            more_entries = entries_for(ai_audit_events + more_events, sources + sources)

            expect { described_class.stream(more_entries) }.not_to exceed_all_query_limit(control)
          end

          it 'uses the containers it is given' do
            batch = entries_for(ai_audit_events, sources)
            expect(::Project).not_to receive(:find_by_id)

            described_class.stream(batch)
          end
        end
      end

      context 'when the instance has a streaming destination' do
        before do
          create(:audit_events_instance_external_streaming_destination)
        end

        it 'enqueues the streaming worker' do
          expect(::AuditEvents::AiAuditEventStreamingWorker)
            .to receive(:perform_async).with(ai_audit_event.streaming_json)

          stream
        end
      end

      context 'when SilentMode is enabled' do
        before do
          create(:audit_events_group_external_streaming_destination, group: group)
          allow(::Gitlab::SilentMode).to receive(:enabled?).and_return(true)
        end

        it 'does not enqueue the worker' do
          expect(::AuditEvents::AiAuditEventStreamingWorker).not_to receive(:perform_async)

          stream
        end
      end
    end
  end
end
