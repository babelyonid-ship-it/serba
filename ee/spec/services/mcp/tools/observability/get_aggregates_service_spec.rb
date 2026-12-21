# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mcp::Tools::Observability::GetAggregatesService, feature_category: :observability do
  using RSpec::Parameterized::TableSyntax

  let_it_be(:developer) { create(:user) }
  let_it_be(:reporter) { create(:user) }
  let_it_be(:group) { create(:group, developers: [developer], reporters: [reporter]) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:setting) do
    create(:observability_group_o11y_setting, group: group, o11y_service_url: 'https://tenant.gitlab-o11y.com')
  end

  let(:user) { developer }
  let(:service) { described_class.new(name: 'get_observability_aggregates') }
  let(:query_range_url) { 'https://tenant.gitlab-o11y.com/api/v5/query_range' }
  let(:now) { Time.utc(2026, 12, 9, 12, 0, 0) }
  let(:base_arguments) { { project_id: project.full_path, signal: 'traces', aggregations: ['count()'] } }
  let(:sent_bodies) { [] }

  let(:scalar_data) do
    {
      'type' => 'scalar',
      'data' => { 'results' => [{
        'queryName' => 'A',
        'columns' => [
          { 'name' => 'service.name', 'queryName' => 'A', 'aggregationIndex' => 0, 'columnType' => 'group' },
          { 'name' => '__result_0', 'queryName' => 'A', 'aggregationIndex' => 0, 'columnType' => 'aggregation' },
          { 'name' => '__result_1', 'queryName' => 'A', 'aggregationIndex' => 1, 'columnType' => 'aggregation' }
        ],
        'data' => [['checkout', 120, 350_000_000.5], ['cart', 40, 'n/a']]
      }] }
    }
  end

  let(:time_series_data) do
    {
      'type' => 'time_series',
      'data' => { 'results' => [{
        'queryName' => 'A',
        'aggregations' => [{
          'index' => 0,
          'alias' => '',
          'series' => [{
            'labels' => [{ 'key' => { 'name' => 'service.name' }, 'value' => 'checkout' }],
            'values' => [
              { 'timestamp' => (now - 2.minutes).to_i * 1000, 'value' => 3 },
              { 'timestamp' => (now - 1.minute).to_i * 1000, 'value' => 5.5 }
            ]
          }]
        }]
      }] },
      'meta' => { 'stepIntervals' => { 'A' => 60 } }
    }
  end

  before do
    travel_to(now)
    service.set_cred(current_user: user, access_token: build_stubbed(:personal_access_token, user: user))
  end

  def execute(arguments)
    service.execute(request: nil, params: { name: 'get_observability_aggregates', arguments: arguments })
  end

  def stub_query_range(data, status: 200)
    stub_request(:post, query_range_url).to_return do |request|
      sent_bodies << Gitlab::Json::SafeParser.parse(request.body)
      {
        status: status,
        body: Gitlab::Json.dump(status == 200 ? { status: 'success', data: data } : data),
        headers: { 'Content-Type' => 'application/json' }
      }
    end
  end

  def sent_spec
    sent_bodies.last.dig('compositeQuery', 'queries', 0, 'spec')
  end

  describe 'class configuration' do
    it 'registers a read-only tool in the observability toolset', :aggregate_failures do
      metadata = described_class.version_metadata('0.1.0')

      expect(metadata[:toolset]).to eq(:observability)
      expect(metadata[:annotations]).to eq(
        { title: 'Get observability aggregates', readOnlyHint: true, idempotentHint: true, openWorldHint: false }
      )
    end

    it 'defines the input schema' do
      expect(described_class.version_metadata('0.1.0')[:input_schema]).to eq(
        type: 'object',
        required: %w[signal aggregations],
        properties: {
          url: { type: 'string', description: 'GitLab URL of the project or group.' },
          project_id: {
            type: 'string',
            description: 'ID or full path of the project, for example gitlab-org/gitlab. Results cover the ' \
              'nearest group with Observability set up, not only this project, and tool rules for that group apply.'
          },
          group_id: { type: 'string', description: 'ID or full path of the group, for example gitlab-org.' },
          signal: { type: 'string', enum: %w[logs traces], description: 'Telemetry signal to aggregate.' },
          aggregations: {
            type: 'array',
            items: { type: 'string', minLength: 1 },
            minItems: 1,
            maxItems: 5,
            uniqueItems: true,
            description: 'Aggregate expressions, for example count(), countIf(has_error = true), ' \
              'p95(duration_nano), avg(http.response.size), or rate().'
          },
          filter: {
            type: 'string',
            description: "Filter expression, for example service.name = 'checkout' AND has_error = true. " \
              'Use list_observability_fields to find field names.'
          },
          group_by: {
            type: 'array',
            items: { type: 'string', minLength: 1 },
            maxItems: 3,
            uniqueItems: true,
            description: 'Field names to group by, for example service.name. Leave out to get one value.'
          },
          order_by: {
            type: 'string',
            description: 'An expression from aggregations or a group_by field, then asc or desc, for ' \
              'example p95(duration_nano) desc. Sorts by the first aggregation, highest first, when omitted.'
          },
          step_interval: {
            type: 'integer',
            minimum: 60,
            description: 'Seconds per point. When set, returns a time series instead of one value per group. ' \
              'Raised when needed so a series has at most 300 points and groups x aggregations x points stays ' \
              'at or under 3000 per call. metadata.step_interval returns the step used.'
          },
          start: {
            type: 'string',
            description: 'Start of the window: RFC 3339 time, or a duration before now in minutes, hours, or ' \
              'days, such as 30m, 1h, or 7d. At most 30 days before end. Covers the last hour when omitted.'
          },
          end: { type: 'string', description: 'End of the window: RFC 3339 time. Ends now when omitted.' },
          limit: {
            type: 'integer',
            minimum: 1,
            maximum: 100,
            description: 'Maximum number of groups to return, at most 100. At most 10 when step_interval is ' \
              'set; higher values return a bad request error. Returns up to 10 groups when omitted.'
          }
        }
      )
    end
  end

  describe '#execute' do
    context 'without step_interval' do
      it 'returns one row per group for the last hour', :aggregate_failures do
        stub_query_range(scalar_data)

        result = execute(base_arguments.merge(aggregations: ['count()', 'p95(duration_nano)'],
          group_by: ['service.name']))

        expect(result[:isError]).to be(false)
        expect(result[:structuredContent]).to eq(
          signal: 'traces',
          rows: [
            { group: { 'service.name' => 'checkout' },
              values: { 'count()' => 120, 'p95(duration_nano)' => 350_000_000.5 } },
            { group: { 'service.name' => 'cart' }, values: { 'count()' => 40, 'p95(duration_nano)' => nil } }
          ],
          metadata: { group: group.full_path, start: '2026-12-09T11:00:00Z', end: '2026-12-09T12:00:00Z',
                      limit: 10 }
        )
        expect(sent_bodies.last).to include(
          'schemaVersion' => 'v1',
          'start' => (now - 1.hour).to_i * 1000,
          'end' => now.to_i * 1000,
          'requestType' => 'scalar',
          'formatOptions' => { 'formatTableResultForUI' => false, 'fillGaps' => false }
        )
        expect(sent_spec).to eq(
          'name' => 'A',
          'signal' => 'traces',
          'aggregations' => [{ 'expression' => 'count()' }, { 'expression' => 'p95(duration_nano)' }],
          'groupBy' => [{ 'name' => 'service.name' }],
          'order' => [{ 'key' => { 'name' => 'count()' }, 'direction' => 'desc' }],
          'limit' => 10
        )
      end

      it 'passes the filter, limit and window to the instance', :aggregate_failures do
        stub_query_range(scalar_data)

        execute(base_arguments.merge(signal: 'logs', filter: "severity_text = 'ERROR'", limit: 50,
          start: '2026-12-01T00:00:00Z', end: '2026-12-02T00:00:00+01:00'))

        expect(sent_bodies.last).to include('start' => Time.utc(2026, 12, 1).to_i * 1000,
          'end' => Time.utc(2026, 12, 1, 23).to_i * 1000)
        expect(sent_spec).to include('signal' => 'logs', 'filter' => { 'expression' => "severity_text = 'ERROR'" },
          'limit' => 50)
      end

      where(:order_by, :key, :direction) do
        'p95(duration_nano) asc'         | 'p95(duration_nano)'        | 'asc'
        'countIf(has_error = true) DESC' | 'countIf(has_error = true)' | 'desc'
        'service.name'                   | 'service.name'              | 'desc'
        'countIf(has_error = true)'      | 'countIf(has_error = true)' | 'desc'
      end

      with_them do
        it 'sends the order to the instance' do
          stub_query_range(scalar_data)

          execute(base_arguments.merge(order_by: order_by))

          expect(sent_spec['order']).to eq([{ 'key' => { 'name' => key }, 'direction' => direction }])
        end
      end

      it 'truncates group names and values from the instance' do
        stub_query_range({ 'data' => { 'results' => [{
          'columns' => [{ 'name' => 'n' * 300, 'columnType' => 'group' },
            { 'aggregationIndex' => 0, 'columnType' => 'aggregation' }],
          'data' => [['v' * 300, 1]]
        }] } })

        rows = execute(base_arguments)[:structuredContent][:rows]

        expect(rows).to eq([{ group: { "#{'n' * 253}..." => "#{'v' * 253}..." }, values: { 'count()' => 1 } }])
      end

      it 'skips malformed columns and names aggregations without an integer index by that index' do
        stub_query_range({ 'data' => { 'results' => [{
          'columns' => ['column', { 'name' => 'service.name', 'columnType' => 'group' },
            { 'aggregationIndex' => 'first', 'columnType' => 'aggregation' }],
          'data' => [['ignored', 'checkout', 1]]
        }] } })

        rows = execute(base_arguments)[:structuredContent][:rows]

        expect(rows).to eq([{ group: { 'service.name' => 'checkout' }, values: { 'first' => 1 } }])
      end
    end

    context 'with step_interval' do
      it 'returns a time series per group and aggregation', :aggregate_failures do
        stub_query_range(time_series_data)

        result = execute(base_arguments.merge(group_by: ['service.name'], step_interval: 60, limit: 5))

        expect(result[:structuredContent]).to eq(
          signal: 'traces',
          series: [{
            aggregation: 'count()',
            group: { 'service.name' => 'checkout' },
            points: [['2026-12-09T11:58:00Z', 3], ['2026-12-09T11:59:00Z', 5.5]]
          }],
          metadata: { group: group.full_path, start: '2026-12-09T11:00:00Z', end: '2026-12-09T12:00:00Z',
                      limit: 5, step_interval: 60 }
        )
        expect(sent_bodies.last['requestType']).to eq('time_series')
        expect(sent_spec).to include('stepInterval' => 60, 'limit' => 5)
      end

      where(:start, :group_by, :limit, :aggregations, :step_interval, :sent_step) do
        '1h'  | []               | nil | ['count()']                       | 60  | 60
        '1h'  | []               | nil | ['count()']                       | 600 | 600
        '24h' | []               | nil | ['count()']                       | 60  | 300
        '24h' | ['service.name'] | nil | ['count()', 'p95(duration_nano)'] | 60  | 600
        '24h' | ['service.name'] | 1   | ['count()']                       | 60  | 300
        '30d' | []               | nil | ['count()']                       | 60  | 8700
        '1h'  | ['service.name'] | 10  | %w[a() b() c() d() e()]           | 60  | 120
      end

      with_them do
        it 'sends the requested step, or the smallest whole minute that keeps each series within 300 points ' \
          'and its share of 3,000 values', :aggregate_failures do
          stub_query_range(time_series_data.merge('meta' => {}))

          result = execute(base_arguments.merge(start: start, group_by: group_by, limit: limit,
            aggregations: aggregations, step_interval: step_interval).compact)

          expect(sent_spec['stepInterval']).to eq(sent_step)
          expect(result[:structuredContent][:metadata][:step_interval]).to eq(sent_step)
        end
      end

      it 'returns the step the instance used when it raised it further' do
        stub_query_range(time_series_data.merge('meta' => { 'stepIntervals' => { 'A' => 900 } }))

        result = execute(base_arguments.merge(step_interval: 60))

        expect(result[:structuredContent][:metadata][:step_interval]).to eq(900)
      end

      it 'caps the points of each series at its share of the budget, keeping the newest', :aggregate_failures do
        values = Array.new(400) { |i| { 'timestamp' => ((now - 1.hour).to_i * 1000) + (i * 1000), 'value' => i } }
        data = time_series_data.deep_dup
        data['data']['results'][0]['aggregations'][0]['series'][0]['values'] = values
        stub_query_range(data)

        points = execute(base_arguments.merge(step_interval: 60))[:structuredContent][:series].first[:points]

        expect(points.size).to eq(300)
        expect(points.first.last).to eq(100)
        expect(points.last.last).to eq(399)
      end

      it 'skips malformed labels and points' do
        data = time_series_data.deep_dup
        data['data']['results'][0]['aggregations'][0]['series'][0].merge!(
          'labels' => ['label', { 'key' => 'service.name', 'value' => 'cart' },
            { 'key' => { 'name' => 'service.name' }, 'value' => 'checkout' }],
          'values' => ['point', { 'timestamp' => 'soon', 'value' => 1 },
            { 'timestamp' => (now - 1.minute).to_i * 1000, 'value' => 3 }]
        )
        stub_query_range(data)

        series = execute(base_arguments.merge(step_interval: 60))[:structuredContent][:series]

        expect(series).to eq([{ aggregation: 'count()', group: { 'service.name' => 'checkout' },
                                points: [['2026-12-09T11:59:00Z', 3]] }])
      end
    end

    context 'when the instance response has the wrong shape' do
      where(:step_interval, :data) do
        nil | 'none'
        nil | {}
        nil | { 'data' => [] }
        nil | { 'data' => { 'results' => 'none' } }
        nil | { 'data' => { 'results' => ['result'] } }
        nil | { 'data' => { 'results' => [{ 'columns' => 'none', 'data' => [[1]] }] } }
        nil | { 'data' => { 'results' => [{ 'columns' => [], 'data' => 'none' }] } }
        nil | { 'data' => { 'results' => [{ 'columns' => [] }] } }
        60  | { 'data' => { 'results' => [{ 'aggregations' => 'none' }] } }
        60  | { 'data' => { 'results' => [{ 'queryName' => 'A' }] } }
      end

      with_them do
        it 'returns an error, not an empty result', :aggregate_failures do
          stub_query_range(data)

          result = execute(base_arguments.merge(step_interval: step_interval).compact)

          expect(result[:isError]).to be(true)
          expect(result[:reason]).to eq(Mcp::Tools::Base::Response::Reason::ERROR)
          expect(result[:content].first[:text]).to eq('Observability instance returned a malformed response')
        end
      end
    end

    context 'when the instance finds no data or returns malformed entries' do
      where(:step_interval, :key, :data) do
        nil | :rows   | { 'data' => { 'results' => [] } }
        nil | :rows   | { 'data' => { 'results' => [{ 'columns' => [{ 'columnType' => 'group' }], 'data' => nil }] } }
        nil | :rows   | { 'data' => { 'results' => [{ 'columns' => [{ 'columnType' => 'group' }], 'data' => [1] }] } }
        60  | :series | { 'data' => { 'results' => [] } }
        60  | :series | { 'data' => { 'results' => [{ 'aggregations' => nil }] } }
        60  | :series | { 'data' => { 'results' => [{ 'aggregations' => [{ 'index' => 0, 'series' => 'none' }] }] } }
        60  | :series | { 'data' => { 'results' => [{ 'aggregations' => ['bucket'] }] } }
        60  | :series | { 'data' => { 'results' => [{ 'aggregations' => [{ 'index' => 0, 'series' => ['entry'] }] }] } }
      end

      with_them do
        it 'returns an empty result', :aggregate_failures do
          stub_query_range(data)

          result = execute(base_arguments.merge(step_interval: step_interval).compact)

          expect(result[:isError]).to be(false)
          expect(result[:structuredContent][key]).to eq([])
        end
      end
    end

    context 'when the arguments are invalid' do
      where(:arguments, :message) do
        { start: 'yesterday' }                         | 'start must be an RFC 3339 time'
        { start: '2026-12-09T11:00:00' }               | 'start must be an RFC 3339 time'
        { end: '1h' }                                  | 'end must be an RFC 3339 time'
        { aggregations: ['count()', 'count()'] }       | 'aggregations'
        { group_by: ['service.name', 'service.name'] } | 'group_by'
        { start: '31d' }                               | 'start must be at most 30 days before end'
        { start: '2026-12-09T13:00:00Z' }              | 'start must be before end'
        { start: '2h', end: '2026-12-09T09:00:00Z' }   | 'start must be before end'
        { step_interval: 60, limit: 11 }               | 'limit must be at most 10 when step_interval is set'
      end

      with_them do
        it 'returns a bad request error without calling the instance', :aggregate_failures do
          result = execute(base_arguments.merge(arguments))

          expect(result[:reason]).to eq(Mcp::Tools::Base::Response::Reason::BAD_REQUEST)
          expect(result[:content].first[:text]).to include(message)
          expect(a_request(:any, /gitlab-o11y/)).not_to have_been_made
        end
      end
    end

    context 'when the call is not allowed on the group that owns the instance' do
      where(:user, :mcp_tools_enabled, :token_factory) do
        ref(:reporter)  | true  | :personal_access_token
        ref(:developer) | false | :personal_access_token
        ref(:developer) | true  | :granular_pat
      end

      with_them do
        before do
          stub_feature_flags(mcp_observability_tools: mcp_tools_enabled)
          service.set_cred(current_user: user, access_token: create(token_factory, user: user))
        end

        it 'returns an unauthorized error without calling the instance', :aggregate_failures do
          result = execute(base_arguments)

          expect(result[:reason]).to eq(Mcp::Tools::Base::Response::Reason::UNAUTHORIZED)
          expect(a_request(:any, /gitlab-o11y/)).not_to have_been_made
        end
      end
    end

    context 'when the instance rejects the query' do
      it 'returns the instance error so the caller can fix the expression', :aggregate_failures do
        stub_query_range({ status: 'error', error: { message: 'unknown function p96' } }, status: 400)

        result = execute(base_arguments.merge(aggregations: ['p96(duration_nano)']))

        expect(result[:reason]).to eq(Mcp::Tools::Base::Response::Reason::BAD_REQUEST)
        expect(result[:content].first[:text]).to eq('Observability request failed: unknown function p96')
      end
    end

    context 'when the user is rate limited' do
      before do
        allow(Gitlab::ApplicationRateLimiter).to receive(:throttled?).and_call_original
        allow(Gitlab::ApplicationRateLimiter).to receive(:throttled?)
          .with(:observability_mcp_query, scope: { user: user }).and_return(true)
      end

      it 'returns a rate limited error without calling the instance', :aggregate_failures do
        result = execute(base_arguments)

        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include('observability_mcp_query')
        expect(a_request(:any, /gitlab-o11y/)).not_to have_been_made
      end
    end
  end
end
