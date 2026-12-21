# frozen_string_literal: true

require 'spec_helper'

RSpec.describe API::Mcp::Handlers::ListTools, feature_category: :mcp_server do
  let(:manager) { instance_double(Mcp::Tools::Manager, list_tools: {}) }
  let(:logger) { instance_double(Gitlab::Mcp::Logger) }
  let_it_be(:current_user) { create(:user) }

  subject(:handler) { described_class.new(manager) }

  before do
    allow(Gitlab::Mcp::Logger).to receive(:build).and_return(logger)
    allow(logger).to receive(:conditional_info)
  end

  describe '#invoke' do
    let(:options) do
      instance_double(Gitlab::Mcp::RequestOptions, allowed_tools: nil, allowed_toolsets: nil, toolset_selection: nil,
        tool_name_prefix: nil, read_only?: false, include_named_unlisted?: false)
    end

    it 'rejects an invalid read-only header before listing, tracking or logging tools', :aggregate_failures do
      allow(options).to receive(:read_only?).and_raise(ArgumentError, 'invalid read-only header')

      expect { handler.invoke(current_user, options: options) }
        .to raise_error(ArgumentError, 'invalid read-only header')
        .and not_trigger_internal_events('list_mcp_tools')

      expect(manager).not_to have_received(:list_tools)
      expect(logger).not_to have_received(:conditional_info)
    end

    it 'tracks the list tools event' do
      expect { handler.invoke(current_user, options: options) }
        .to trigger_internal_events('list_mcp_tools')
        .with(user: current_user, additional_properties: { read_only: 'false' })
        .and increment_usage_metrics(
          'counts.count_total_list_mcp_tools_weekly',
          'counts.count_total_list_mcp_tools_monthly',
          'counts.count_total_list_mcp_tools'
        )
    end

    it 'logs the tools list request' do
      handler.invoke(current_user, options: options)

      expect(logger).to have_received(:conditional_info).with(
        current_user,
        message: 'MCP tools list',
        event_name: 'tools_list',
        ai_component: 'mcp_server',
        tool_count: 0,
        read_only: 'false'
      )
    end

    context 'with a toolset selection' do
      let(:allowed_tools) { nil }
      let(:selection) { { source: 'explicit', names: %w[code_security wikis] } }
      let(:properties) do
        { toolset_source: 'explicit', requested_toolsets: 'code_security,wikis', tools_header_present: 'false',
          read_only: 'false' }
      end

      subject(:invoke) { handler.invoke(current_user, options: options) }

      before do
        allow(options).to receive_messages(allowed_tools: allowed_tools, toolset_selection: selection)
      end

      it 'tracks and logs an explicit selection' do
        expect { invoke }
          .to trigger_internal_events('list_mcp_tools')
          .with(user: current_user, additional_properties: properties)

        expect(logger).to have_received(:conditional_info).with(
          current_user, message: 'MCP tools list', event_name: 'tools_list', ai_component: 'mcp_server',
          tool_count: 0, **properties
        )
      end

      context 'with the default source' do
        let(:selection) { { source: 'default', names: [] } }

        it 'omits requested_toolsets' do
          expect { invoke }
            .to trigger_internal_events('list_mcp_tools')
            .with(user: current_user,
              additional_properties: { toolset_source: 'default', tools_header_present: 'false', read_only: 'false' })
        end
      end

      context 'with the all source' do
        let(:selection) { { source: 'all', names: [] } }

        it 'omits requested_toolsets' do
          expect { invoke }
            .to trigger_internal_events('list_mcp_tools')
            .with(user: current_user, additional_properties: { toolset_source: 'all', tools_header_present: 'false',
                                                               read_only: 'false' })
        end
      end

      context 'when tool names are given' do
        let(:allowed_tools) { %w[get_work_item secret_tool] }
        let(:manager) do
          instance_double(Mcp::Tools::Manager, list_tools: {}, resolve_alias: 'resolved_name')
        end

        it 'flags the header but never records tool names' do
          allow(logger).to receive(:warn)

          expect { invoke }
            .to trigger_internal_events('list_mcp_tools')
            .with(user: current_user, additional_properties: properties.merge(tools_header_present: 'true',
              read_only: 'false'))

          expect(logger).to have_received(:conditional_info) do |_user, **log|
            expect(log.values.join(',')).not_to include('get_work_item', 'secret_tool', 'resolved_name')
          end
        end
      end
    end

    it 'tracks and logs read-only selection' do
      allow(options).to receive(:read_only?).and_return(true)

      expect { handler.invoke(current_user, options: options) }
        .to trigger_internal_events('list_mcp_tools')
        .with(user: current_user, additional_properties: { read_only: 'true' })

      expect(logger).to have_received(:conditional_info).with(
        current_user, hash_including(read_only: 'true'))
    end

    context 'when read_only is true with mixed tool annotations' do
      let(:read_only_tool) do
        instance_double(
          Mcp::Tools::Base::ApiTool,
          description: 'Read tool',
          input_schema: { type: 'object', properties: {} },
          icons: [],
          annotations: { readOnlyHint: true },
          toolset: :core,
          version: '0.1.0',
          available?: true,
          unlisted?: false
        )
      end

      let(:write_tool) do
        instance_double(
          Mcp::Tools::Base::ApiTool,
          annotations: { readOnlyHint: false },
          available?: true,
          unlisted?: false
        )
      end

      let(:destructive_tool) do
        instance_double(
          Mcp::Tools::Base::ApiTool,
          annotations: { readOnlyHint: true, destructiveHint: true },
          available?: true,
          unlisted?: false
        )
      end

      let(:string_hint_tool) do
        instance_double(Mcp::Tools::Base::ApiTool, annotations: { readOnlyHint: 'true' })
      end

      let(:missing_hint_tool) do
        instance_double(
          Mcp::Tools::Base::ApiTool,
          annotations: {},
          available?: true,
          unlisted?: false
        )
      end

      let(:manager) do
        instance_double(
          Mcp::Tools::Manager,
          list_tools: {
            'read_tool' => read_only_tool,
            'write_tool' => write_tool,
            'destructive_tool' => destructive_tool,
            'string_hint_tool' => string_hint_tool,
            'missing_hint_tool' => missing_hint_tool
          }
        )
      end

      it 'returns only tools with readOnlyHint set to true and no destructiveHint: true', :aggregate_failures do
        allow(options).to receive(:read_only?).and_return(true)

        result = handler.invoke(current_user, options: options)

        expect(result[:tools].pluck(:name)).to eq(['read_tool'])
        expect(logger).to have_received(:conditional_info).with(
          current_user, hash_including(tool_count: 1, read_only: 'true')
        )
      end
    end

    it 'omits toolset fields when no selection is given' do
      handler.invoke(current_user, options: options)

      expect(logger).to have_received(:conditional_info) do |_user, **log|
        expect(log.keys).not_to include(:toolset_source, :requested_toolsets, :tools_header_present)
      end
    end
  end
end
