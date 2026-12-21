# frozen_string_literal: true

require 'spec_helper'
require 'gitlab/duo_workflow_service'

RSpec.describe API::Ai::DuoWorkflows::Workflows, :with_current_organization, feature_category: :runner_execution do # rubocop:disable RSpec/SpecFilePathFormat -- split from workflows_spec.rb by endpoint
  include_context 'with Duo Workflows API setup'

  describe 'GET /ai/duo_workflows/workflows/:workflow_id/trace.jsonl' do
    let(:path) { "/ai/duo_workflows/workflows/#{workflow.id}/trace.jsonl" }

    it_behaves_like 'a per-user Duo session rate limit', :duo_workflow_trace_read do
      let(:rate_limited_request) { get api(path, user) }
    end

    context 'when the workflow is not found' do
      let(:path) { "/ai/duo_workflows/workflows/#{non_existing_record_id}/trace.jsonl" }

      it 'returns 404 without counting the request', :aggregate_failures do
        get api(path, user)

        expect(response).to have_gitlab_http_status(:not_found)
        expect(Gitlab::ApplicationRateLimiter).not_to have_received(:throttled_request?)
          .with(anything, anything, :duo_workflow_trace_read, anything)
      end
    end

    context 'when identity verification blocks reading a session the user owns' do
      include_context 'when identity verification blocks the user'

      before do
        # find_workflow! only reaches the identity verification branch once the read ability has failed
        allow(Ability).to receive(:allowed?).and_call_original
        allow(Ability).to receive(:allowed?).with(user, :read_duo_workflow, workflow).and_return(false)
      end

      it 'names identity verification rather than returning a bare 403', :aggregate_failures do
        get api(path, user)

        expect(response).to have_gitlab_http_status(:forbidden)
        expect(json_response['message']).to include('Identity verification is required')
      end

      it 'names it on the full=true path, which looks the session up by owner', :aggregate_failures do
        get api("#{path}?full=true", user)

        expect(response).to have_gitlab_http_status(:forbidden)
        expect(json_response['message']).to include('Identity verification is required')
      end
    end

    context 'when the workflow has no checkpoints and no goal' do
      before do
        workflow.update!(goal: nil)
      end

      it 'returns an empty body with application/x-ndjson content type', :aggregate_failures do
        get api(path, user)

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.content_type).to include('application/x-ndjson')
        expect(response.body).to eq('')
      end
    end

    context 'when the workflow has a goal' do
      it 'returns the goal as the first line with channel "goal"' do
        get api(path, user)

        first_line = Gitlab::Json::SafeParser.parse(response.body.lines.first)
        expect(first_line).to eq('channel' => 'goal', 'value' => workflow.reload.goal)
      end
    end

    context 'when the flow keeps only metadata' do
      before do
        workflow.update_column(:workflow_definition, ::Ai::Catalog::FoundationalFlow::BL_SECURITY_FLOW_REFERENCE)
        create(:duo_workflows_checkpoint, workflow: workflow, project: project,
          checkpoint: { channel_values: {
            status: 'Completed',
            plan: { steps: [{ description: 'model plan' }] },
            ui_chat_log: [
              { status: 'success', content: 'model output', message_type: 'tool',
                tool_info: { name: 'read_file', args: { path: 'secret.rb' } } }
            ]
          } },
          metadata: { step: 1, source: 'loop', parents: {} })
      end

      it 'returns status and the chat log without its text', :aggregate_failures do
        get api(path, user)

        expect(response).to have_gitlab_http_status(:ok)
        lines = response.body.split("\n")
          .map { |l| Gitlab::Json::SafeParser.parse(l) }
          .reject { |l| l['channel'] == 'goal' }
        expect(lines.pluck('channel')).to contain_exactly('status', 'ui_chat_log')
        expect(lines.find { |l| l['channel'] == 'ui_chat_log' }).to include(
          'content' => '', 'tool_info' => { 'name' => 'read_file', 'args' => {} }
        )
        expect(response.body).not_to include('model output', 'secret.rb', 'model plan')
      end

      it 'refuses full=true' do
        get api("#{path}?full=true", user)

        expect(response).to have_gitlab_http_status(:forbidden)
      end
    end

    context 'when the latest checkpoint has a ui_chat_log' do
      let_it_be(:checkpoint) do
        create(:duo_workflows_checkpoint, workflow: workflow, project: project,
          checkpoint: { channel_values: { ui_chat_log: [
            { status: 'success', content: 'step one', message_type: 'human' },
            { status: 'success', content: 'step two', message_type: 'ai' }
          ] } },
          metadata: { step: 1, source: 'loop', parents: {} })
      end

      it 'returns one JSONL line per ui_chat_log entry with channel property', :aggregate_failures do
        get api(path, user)

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.content_type).to include('application/x-ndjson')

        lines = response.body.split("\n").map { |l| Gitlab::Json::SafeParser.parse(l) }
        channel_lines = lines.reject { |l| l['channel'] == 'goal' }
        expect(channel_lines.length).to eq(2)
        expect(channel_lines[0]).to include('channel' => 'ui_chat_log', 'content' => 'step one')
        expect(channel_lines[1]).to include('channel' => 'ui_chat_log', 'content' => 'step two')
      end

      context 'when an earlier checkpoint exists' do
        before do
          # Use a fixed thread_ts that lexicographically precedes any real UUIDv7
          # (current timestamps produce "019..." or "018..." prefixes).
          # The latest checkpoint is cumulative and already contains all data.
          create(:duo_workflows_checkpoint, workflow: workflow, project: project,
            thread_ts: '00000000-0000-7000-0000-000000000001',
            checkpoint: { channel_values: { ui_chat_log: [{ status: 'success', content: 'step zero' }] } },
            metadata: { step: 0, source: 'loop', parents: {} })
        end

        it 'returns only data from the latest checkpoint' do
          get api(path, user)

          lines = response.body.split("\n").map { |l| Gitlab::Json::SafeParser.parse(l) }
          content_lines = lines.reject { |l| l['channel'] == 'goal' }
          expect(content_lines.map { |l| l['content'] }).to match_array(['step one', 'step two'])
        end
      end
    end

    context 'when the latest checkpoint has multiple channels' do
      let_it_be(:checkpoint) do
        create(:duo_workflows_checkpoint, workflow: workflow, project: project,
          checkpoint: { channel_values: {
            ui_chat_log: [{ status: 'success', content: 'hello', message_type: 'human' }],
            status: 'running',
            plan: { 'steps' => [] }
          } },
          metadata: { step: 0, source: 'loop', parents: {} })
      end

      it 'returns lines for all channels with a channel property', :aggregate_failures do
        get api(path, user)

        lines = response.body.split("\n").map { |l| Gitlab::Json::SafeParser.parse(l) }
        channels = lines.map { |l| l['channel'] }

        expect(channels).to include('ui_chat_log', 'status', 'plan')
        expect(lines.find { |l| l['channel'] == 'ui_chat_log' }).to include('content' => 'hello')
        expect(lines.find { |l| l['channel'] == 'status' }).to include('value' => 'running')
        expect(lines.find { |l| l['channel'] == 'plan' }).to include('value' => { 'steps' => [] })
      end
    end

    context 'when a channel value is a hash containing sub-arrays' do
      let_it_be(:checkpoint) do
        create(:duo_workflows_checkpoint, workflow: workflow, project: project,
          checkpoint: { channel_values: {
            conversation_history: {
              developer_agent: [
                { type: 'AIMessage', content: 'step one' },
                { type: 'ToolMessage', content: 'result' }
              ]
            }
          } },
          metadata: { step: 0, source: 'loop', parents: {} })
      end

      it 'expands sub-arrays into individual lines with dotted channel names', :aggregate_failures do
        get api("#{path}?full=true", user)

        lines = response.body.split("\n").map { |l| Gitlab::Json::SafeParser.parse(l) }
        channel_lines = lines.reject { |l| l['channel'] == 'goal' }
        expect(channel_lines.length).to eq(2)
        expect(channel_lines[0]).to include('channel' => 'conversation_history.developer_agent', 'type' => 'AIMessage')
        expect(channel_lines[1]).to include('channel' => 'conversation_history.developer_agent',
          'type' => 'ToolMessage')
      end
    end

    context 'with internal channels and the full parameter' do
      let_it_be(:checkpoint) do
        create(:duo_workflows_checkpoint, workflow: workflow, project: project,
          checkpoint: { channel_values: {
            ui_chat_log: [{ status: 'success', content: 'hello', message_type: 'human' }],
            status: 'running',
            plan: { 'steps' => [] },
            conversation_history: {
              developer_agent: [{ type: 'ToolMessage', content: 'secret-bearing tool output' }]
            },
            handover: [{ type: 'SystemMessage', content: 'handover summary' }]
          } },
          metadata: { step: 0, source: 'loop', parents: {} })
      end

      context 'when the owner omits the full parameter' do
        it 'returns only safe channels' do
          get api(path, user)

          channels = response.body.split("\n").map { |l| Gitlab::Json::SafeParser.parse(l)['channel'] }
          expect(channels).to include('ui_chat_log', 'status', 'plan', 'goal')
          expect(channels).not_to include(a_string_starting_with('conversation_history'), 'handover')
        end
      end

      context 'when the owner requests full=true' do
        it 'returns all channels' do
          get api("#{path}?full=true", user)

          channels = response.body.split("\n").map { |l| Gitlab::Json::SafeParser.parse(l)['channel'] }
          expect(channels).to include('ui_chat_log', 'status', 'plan', 'goal',
            'conversation_history.developer_agent', 'handover')
        end
      end

      context 'when a non-owner with pipeline access requests full=true' do
        let_it_be(:other_user) { create(:user, maintainer_of: project) }

        before do
          workflow.update!(environment: :web)
        end

        it 'returns 404 not found' do
          get api("#{path}?full=true", other_user)

          expect(response).to have_gitlab_http_status(:not_found)
        end
      end

      context 'when a non-owner with pipeline access omits the full parameter' do
        let_it_be(:other_user) { create(:user, maintainer_of: project) }

        before do
          workflow.update!(environment: :web)
        end

        it 'returns only safe channels' do
          get api(path, other_user)

          channels = response.body.split("\n").map { |l| Gitlab::Json::SafeParser.parse(l)['channel'] }
          expect(channels).to include('ui_chat_log', 'status', 'plan', 'goal')
          expect(channels).not_to include(a_string_starting_with('conversation_history'), 'handover')
        end
      end
    end

    context 'when the workflow is a private messaging session (slack)' do
      before do
        workflow.update!(environment: :web, messaging_callback_context: { 'adapter' => 'slack' })
      end

      it 'stays readable by the invoker' do
        get api(path, user)

        expect(response).to have_gitlab_http_status(:ok)
      end

      context 'when requested by a non-owner with pipeline access' do
        let_it_be(:other_user) { create(:user, maintainer_of: project) }

        it 'returns 404, indistinguishable from an unknown id', :aggregate_failures do
          get api(path, other_user)

          expect(response).to have_gitlab_http_status(:not_found)

          get api("/ai/duo_workflows/workflows/#{non_existing_record_id}/trace.jsonl", other_user)
          expect(response).to have_gitlab_http_status(:not_found)
        end
      end
    end

    context 'with incremental checkpoint blobs' do
      # The header carries different content than the blobs so we can tell which
      # source the trace was built from.
      let_it_be(:checkpoint) do
        create(:duo_workflows_checkpoint, workflow: workflow, project: project, current_thread: 0,
          checkpoint: { channel_values: { ui_chat_log: [{ content: 'from header' }] } },
          metadata: { step: 1, source: 'loop', parents: {} })
      end

      def compressed_json(value)
        Zlib::Deflate.deflate(Gitlab::Json.dump(value))
      end

      # thread_ts matches the header below so the ancestor walk keeps the blobs on-path.
      def create_blob(version:, content:)
        create(:duo_workflows_checkpoint_blob, workflow: workflow, project: project,
          channel: 'ui_chat_log', version: version, current_thread: 0, thread_ts: 'ts-1',
          write_type: 'json', step_action: 'conversation',
          data: compressed_json([{ 'content' => content, 'message_type' => 'ai' }]))
      end

      # Blobs are only read for workflows created with incremental checkpoints
      # enabled (the snapshotted column).
      before do
        workflow.update!(incremental_checkpoints_enabled: true)
      end

      context 'when the workflow has a header and blobs' do
        before do
          create(:duo_workflows_checkpoint_header, workflow: workflow, project: project,
            current_thread: 0, thread_ts: 'ts-1')
          create_blob(version: '1', content: 'from blob one')
          create_blob(version: '2', content: 'from blob two')
        end

        it 'reconstructs channel_values from the blobs via the latest header' do
          get api(path, user)

          expect(response).to have_gitlab_http_status(:ok)
          lines = response.body.split("\n").map { |l| Gitlab::Json::SafeParser.parse(l) }
          contents = lines.select { |l| l['channel'] == 'ui_chat_log' }.map { |l| l['content'] }
          expect(contents).to eq(['from blob one', 'from blob two'])
        end
      end

      context 'when the workflow has incremental checkpoints disabled' do
        before do
          workflow.update!(incremental_checkpoints_enabled: false)
          create_blob(version: '1', content: 'from blob one')
        end

        it 'reads channel_values from the checkpoint header, ignoring blobs' do
          get api(path, user)

          expect(response).to have_gitlab_http_status(:ok)
          lines = response.body.split("\n").map { |l| Gitlab::Json::SafeParser.parse(l) }
          contents = lines.select { |l| l['channel'] == 'ui_chat_log' }.map { |l| l['content'] }
          expect(contents).to eq(['from header'])
        end
      end

      context 'when the workflow has no blobs' do
        before do
          create(:duo_workflows_checkpoint_header, workflow: workflow, project: project,
            current_thread: 0, thread_ts: 'ts-1')
        end

        it 'returns no ui_chat_log because the slim header carries no channel_values' do
          get api(path, user)

          expect(response).to have_gitlab_http_status(:ok)
          lines = response.body.split("\n").map { |l| Gitlab::Json::SafeParser.parse(l) }
          contents = lines.select { |l| l['channel'] == 'ui_chat_log' }.map { |l| l['content'] }
          expect(contents).to be_empty
        end
      end

      context 'with the internal read param' do
        before do
          create(:duo_workflows_checkpoint_header, workflow: workflow, project: project,
            current_thread: 0, thread_ts: 'ts-1')
          create_blob(version: '1', content: 'from blob one')
        end

        def contents
          get api(path, user)

          expect(response).to have_gitlab_http_status(:ok)
          lines = response.body.split("\n").map { |l| Gitlab::Json::SafeParser.parse(l) }
          lines.select { |l| l['channel'] == 'ui_chat_log' }.map { |l| l['content'] }
        end

        context 'when read=incremental forces the blob path' do
          let(:path) { "/ai/duo_workflows/workflows/#{workflow.id}/trace.jsonl?read=incremental" }

          it 'reads channel_values from the blobs' do
            expect(contents).to eq(['from blob one'])
          end
        end

        context 'when read=incremental but the workflow has incremental checkpoints disabled' do
          let(:path) { "/ai/duo_workflows/workflows/#{workflow.id}/trace.jsonl?read=incremental" }

          before do
            workflow.update!(incremental_checkpoints_enabled: false)
          end

          it 'falls back to the legacy path instead of returning an empty trace' do
            expect(contents).to eq(['from header'])
          end
        end

        context 'when read=legacy forces the checkpoints table' do
          let(:path) { "/ai/duo_workflows/workflows/#{workflow.id}/trace.jsonl?read=legacy" }

          it 'reads channel_values from the checkpoint header, ignoring blobs' do
            expect(contents).to eq(['from header'])
          end
        end

        context 'when read is not a recognized value' do
          let(:path) { "/ai/duo_workflows/workflows/#{workflow.id}/trace.jsonl?read=bogus" }

          it 'ignores the override and uses the default read gate' do
            expect(contents).to eq(['from blob one'])
          end
        end
      end
    end

    context 'with blobs spanning multiple threads and a compaction' do
      # Two current_thread groups linked by parent_ts: group 0 holds 'msg a' and
      # status 'running', then a compaction opens group 1 with a ui_chat_log summary
      # snapshot, followed by 'msg b' and status 'completed'.
      def compressed_json(value)
        Zlib::Deflate.deflate(Gitlab::Json.dump(value))
      end

      def create_blob(channel:, thread_ts:, current_thread:, version:, value:, step_action: 'conversation')
        create(:duo_workflows_checkpoint_blob, workflow: workflow, project: project,
          channel: channel, version: version, current_thread: current_thread, thread_ts: thread_ts,
          write_type: 'json', step_action: step_action, data: compressed_json(value))
      end

      def message(content)
        [{ 'content' => content, 'message_type' => 'ai' }]
      end

      before do
        workflow.update!(incremental_checkpoints_enabled: true)

        create(:duo_workflows_checkpoint_header, workflow: workflow, project: project,
          current_thread: 0, thread_ts: 'ts-1', parent_ts: 'ts-0', channel_keys: %w[ui_chat_log status])
        create(:duo_workflows_checkpoint_header, workflow: workflow, project: project,
          current_thread: 1, thread_ts: 'ts-2', parent_ts: 'ts-1', channel_keys: %w[ui_chat_log status])

        create_blob(channel: 'ui_chat_log', thread_ts: 'ts-1', current_thread: 0, version: '1', value: message('msg a'))
        # A scalar has no delta form, so the gateway stamps every status write 'compaction'.
        create_blob(channel: 'status', thread_ts: 'ts-1', current_thread: 0, version: '2', value: 'running',
          step_action: 'compaction')
        create_blob(channel: 'ui_chat_log', thread_ts: 'ts-2', current_thread: 1, version: '3',
          value: message('summary'), step_action: 'compaction')
        create_blob(channel: 'ui_chat_log', thread_ts: 'ts-2', current_thread: 1, version: '4', value: message('msg b'))
        create_blob(channel: 'status', thread_ts: 'ts-2', current_thread: 1, version: '5', value: 'completed',
          step_action: 'compaction')
      end

      def trace_lines(query = '')
        get api("#{path}#{query}", user)

        expect(response).to have_gitlab_http_status(:ok)
        response.body.split("\n").map { |l| Gitlab::Json::SafeParser.parse(l) }
      end

      def contents(query = '')
        trace_lines(query).select { |l| l['channel'] == 'ui_chat_log' }.map { |l| l['content'] }
      end

      def statuses(query = '')
        trace_lines(query).select { |l| l['channel'] == 'status' }.map { |l| l['value'] }
      end

      it 'returns the full cross-thread history by default, including the compaction summary' do
        expect(contents).to eq(['msg a', 'summary', 'msg b'])
      end

      it 'keeps every state change in the full trace' do
        expect(statuses).to eq(%w[running completed])
      end

      it 'returns only the latest thread with thread=latest' do
        expect(contents('?thread=latest')).to eq(['summary', 'msg b'])
        expect(statuses('?thread=latest')).to eq(['completed'])
      end

      it 'returns only the requested thread with thread=<current_thread>' do
        expect(contents('?thread=0')).to eq(['msg a'])
        expect(statuses('?thread=0')).to eq(['running'])
      end

      it 'returns no channel data (200) for a non-integer thread instead of erroring' do
        # contents/statuses assert a 200; a non-integer must not reach the integer column.
        expect(contents('?thread=abc')).to be_empty
        expect(statuses('?thread=abc')).to be_empty
      end

      it 'returns no channel data (200) for an all-digit thread outside the int4 range' do
        # current_thread is a Postgres integer column; an out-of-range value would
        # raise ActiveModel::RangeError if it reached the query.
        oversized = (::Gitlab::Database::MAX_INT_VALUE + 1).to_s

        expect(contents("?thread=#{oversized}")).to be_empty
        expect(statuses("?thread=#{oversized}")).to be_empty
      end

      it 'ignores a nested subagent header sharing the same current_thread id' do
        # A nested subagent lineage can reuse a current_thread id independently of
        # the workflow's own groups; only the top-level lineage should be selected.
        create(:duo_workflows_checkpoint_header, workflow: workflow, project: project,
          current_thread: 0, thread_ts: 'ts-nested', checkpoint_ns: 'research_agent:0f8ba4c5')

        expect(contents('?thread=0')).to eq(['msg a'])
        expect(statuses('?thread=0')).to eq(['running'])
      end
    end

    context 'when the trace is built from checkpoint blobs' do
      let(:blob_count) { 6 }
      let(:decoder) { ::Gitlab::DuoWorkflow::ChannelValuesReconstructor }

      def create_blob(channel:, version:, value:, step_action: 'conversation')
        create(:duo_workflows_checkpoint_blob, workflow: workflow, project: project,
          channel: channel, version: version, current_thread: 0, thread_ts: 'ts-1',
          write_type: 'json', step_action: step_action, data: Zlib::Deflate.deflate(Gitlab::Json.dump(value)))
      end

      def get_trace(query = '')
        get api("#{path}#{query}", user)
      end

      def trace_channels
        response.body.lines.map { |line| Gitlab::Json::SafeParser.parse(line)['channel'] }
      end

      before do
        workflow.update!(incremental_checkpoints_enabled: true)
        create(:duo_workflows_checkpoint_header, workflow: workflow, project: project,
          current_thread: 0, thread_ts: 'ts-1', channel_keys: %w[ui_chat_log status plan])

        blob_count.times do |i|
          create_blob(channel: 'ui_chat_log', version: (i + 1).to_s, value: [{ 'content' => "message #{i}" }])
        end
      end

      context 'when the trace exceeds the size limit' do
        before do
          stub_const('API::Ai::DuoWorkflows::Workflows::TRACE_MAX_RESPONSE_BYTESIZE', 100)
          allow(decoder).to receive(:decode).and_call_original
        end

        it 'stops decoding and returns 413', :aggregate_failures do
          get_trace

          expect(response).to have_gitlab_http_status(:payload_too_large)
          expect(json_response['message']).to include('Workflow trace exceeds maximum allowed size')
          expect(decoder).to have_received(:decode).at_most(blob_count - 1).times
        end
      end

      context 'when the trace is exactly at the size limit' do
        it 'accepts it, and refuses one byte over', :aggregate_failures do
          get_trace
          size = response.body.bytesize

          stub_const('API::Ai::DuoWorkflows::Workflows::TRACE_MAX_RESPONSE_BYTESIZE', size)
          get_trace
          expect(response).to have_gitlab_http_status(:ok)

          stub_const('API::Ai::DuoWorkflows::Workflows::TRACE_MAX_RESPONSE_BYTESIZE', size - 1)
          get_trace
          expect(response).to have_gitlab_http_status(:payload_too_large)
        end
      end

      context 'when the trace has a goal, several channels and a compaction' do
        before do
          create_blob(channel: 'status', version: '10', step_action: 'compaction', value: 'running')
          create_blob(channel: 'status', version: '11', step_action: 'compaction', value: 'completed')
          create_blob(channel: 'plan', version: '12', value: { 'steps' => [] })
          create_blob(channel: 'conversation_history', version: '13', value: { 'agent' => [{ 'm' => 1 }] })
        end

        it 'starts with the goal and leaves out internal channels', :aggregate_failures do
          get_trace

          expect(response).to have_gitlab_http_status(:ok)
          expect(trace_channels.first).to eq('goal')
          expect(trace_channels.tally).to eq('goal' => 1, 'ui_chat_log' => 6, 'status' => 2, 'plan' => 1)
        end

        it 'includes internal channels with full=true', :aggregate_failures do
          get_trace('?full=true')

          expect(response).to have_gitlab_http_status(:ok)
          expect(trace_channels.first).to eq('goal')
          expect(trace_channels.tally)
            .to eq('goal' => 1, 'ui_chat_log' => 6, 'status' => 2, 'plan' => 1, 'conversation_history' => 1)
        end
      end

      context 'when the session keeps only metadata' do
        before do
          workflow.update_column(:workflow_definition, ::Ai::Catalog::FoundationalFlow::BL_SECURITY_FLOW_REFERENCE)
        end

        it 'returns the trace without message content', :aggregate_failures do
          get_trace

          expect(response).to have_gitlab_http_status(:ok)
          expect(trace_channels).to include('ui_chat_log')
          expect(response.body).not_to include('message 0')
        end
      end

      context 'with thread=latest or thread=<id>' do
        before do
          stub_const('API::Ai::DuoWorkflows::Workflows::TRACE_MAX_RESPONSE_BYTESIZE', 100)
          allow(decoder).to receive(:decode).and_call_original
        end

        %w[latest 0].each do |thread|
          it "decodes every blob and keeps the post-build check for thread=#{thread}", :aggregate_failures do
            get_trace("?thread=#{thread}")

            expect(response).to have_gitlab_http_status(:payload_too_large)
            expect(decoder).to have_received(:decode).exactly(blob_count).times
          end
        end
      end

      context 'when the workflow has no goal' do
        before do
          workflow.update!(goal: nil)
        end

        it 'returns the trace without a goal line', :aggregate_failures do
          get_trace

          expect(response).to have_gitlab_http_status(:ok)
          expect(trace_channels).to be_present
          expect(trace_channels).not_to include('goal')
        end
      end

      context 'with a whitespace-only thread' do
        it 'reads it as a thread ID rather than returning the whole trace', :aggregate_failures do
          get_trace('?thread=%20')

          expect(response).to have_gitlab_http_status(:ok)
          expect(trace_channels).to eq(['goal'])
        end
      end
    end

    context 'when the trace exceeds the size limit' do
      before do
        stub_const('API::Ai::DuoWorkflows::Workflows::TRACE_MAX_RESPONSE_BYTESIZE', 10)
        create(:duo_workflows_checkpoint, workflow: workflow, project: project,
          checkpoint: { channel_values: { ui_chat_log: [{ content: 'this content exceeds ten bytes' }] } },
          metadata: { step: 0, source: 'loop', parents: {} })
      end

      it 'returns 413' do
        get api(path, user)

        expect(response).to have_gitlab_http_status(:payload_too_large)
      end
    end

    context 'when the checkpoint has no channel_values' do
      let_it_be(:checkpoint) do
        create(:duo_workflows_checkpoint, workflow: workflow, project: project,
          checkpoint: { channel_values: {} },
          metadata: { step: 0, source: 'loop', parents: {} })
      end

      before do
        workflow.update!(goal: nil)
      end

      it 'returns an empty body', :aggregate_failures do
        get api(path, user)

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.body).to eq('')
      end
    end

    context 'when the user lacks read_duo_workflow permission' do
      before do
        allow(::Gitlab::Llm::StageCheck).to receive(:available?).with(project, :duo_workflow).and_return(false)
      end

      it 'returns 403 forbidden' do
        get api(path, user)

        expect(response).to have_gitlab_http_status(:forbidden)
      end
    end

    context 'when the user does not own the workflow' do
      let_it_be(:other_user) { create(:user, maintainer_of: project) }

      context 'and the workflow is not from a pipeline' do
        it 'returns 403 forbidden' do
          get api(path, other_user)

          expect(response).to have_gitlab_http_status(:forbidden)
        end
      end

      context 'and the workflow is from a pipeline' do
        before do
          workflow.update!(environment: :web)
        end

        it 'returns 200 ok' do
          get api(path, other_user)

          expect(response).to have_gitlab_http_status(:ok)
          expect(response.content_type).to include('application/x-ndjson')
        end
      end
    end

    context 'when the workflow does not exist' do
      let(:path) { "/ai/duo_workflows/workflows/#{non_existing_record_id}/trace.jsonl" }

      it 'returns 404 not found' do
        get api(path, user)

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'when the user is not authenticated' do
      it 'returns 401 unauthorized' do
        get api(path)

        expect(response).to have_gitlab_http_status(:unauthorized)
      end
    end

    context 'when authenticated with a token that has the ai_workflows scope' do
      it 'is allowed for the workflow owner' do
        get api(path, oauth_access_token: ai_workflows_oauth_token)

        expect(response).to have_gitlab_http_status(:ok)
      end

      context 'when the token belongs to a different user' do
        let_it_be(:other_user) { create(:user, maintainer_of: project) }
        let_it_be(:other_ai_workflows_token) do
          create(:oauth_access_token, user: other_user, scopes: [:ai_workflows])
        end

        it 'is forbidden' do
          get api(path, oauth_access_token: other_ai_workflows_token)

          expect(response).to have_gitlab_http_status(:forbidden)
        end
      end
    end

    it_behaves_like 'authorizing granular token permissions', :read_duo_workflow do
      let(:boundary_object) { :user }
      let(:request) { get api(path, personal_access_token: pat) }
    end
  end
end
