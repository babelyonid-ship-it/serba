# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mcp::Tools::Observability::ListFieldsService, feature_category: :observability do
  using RSpec::Parameterized::TableSyntax

  let_it_be(:developer) { create(:user) }
  let_it_be(:reporter) { create(:user) }
  let_it_be(:project_developer) { create(:user) }
  let_it_be(:owner) { create(:user, :with_namespace) }

  let_it_be(:group) { create(:group, developers: [developer], reporters: [reporter]) }
  let_it_be(:subgroup) { create(:group, parent: group) }
  let_it_be(:project) { create(:project, group: subgroup) }
  let_it_be(:setting) do
    create(:observability_group_o11y_setting, group: group, o11y_service_url: 'https://tenant.gitlab-o11y.com')
  end

  let_it_be(:unset_group) { create(:group, developers: [developer]) }
  let_it_be(:unset_project) { create(:project, group: unset_group) }
  let_it_be(:public_project) { create(:project, :public, group: create(:group, :public)) }
  let_it_be(:personal_project) { create(:project, :public, namespace: owner.namespace) }

  let(:user) { developer }
  let(:service) { described_class.new(name: 'list_observability_fields') }
  let(:keys_url) { 'https://tenant.gitlab-o11y.com/api/v1/fields/keys' }
  let(:values_url) { 'https://tenant.gitlab-o11y.com/api/v1/fields/values' }
  let(:not_set_up_message) { 'Observability is not set up for this project or group' }

  let(:keys_data) do
    {
      'keys' => {
        'service.name' => [
          { 'name' => 'service.name', 'fieldContext' => 'resource', 'fieldDataType' => 'string' },
          { 'name' => 'service.name', 'fieldContext' => 'resource', 'fieldDataType' => 'string' }
        ],
        'http.response.status_code' => [
          { 'name' => 'http.response.status_code', 'fieldContext' => 'attribute', 'fieldDataType' => 'int64' }
        ]
      },
      'complete' => true
    }
  end

  before_all do
    project.add_developer(project_developer)
    unset_project.add_developer(project_developer)
  end

  before do
    service.set_cred(current_user: user, access_token: build_stubbed(:personal_access_token, user: user))
  end

  def execute(arguments)
    service.execute(request: nil, params: { name: 'list_observability_fields', arguments: arguments })
  end

  def stub_instance(url, data, status: 200)
    stub_request(:get, url)
      .with(query: hash_including({}))
      .to_return(
        status: status,
        body: Gitlab::Json.dump(status == 200 ? { status: 'success', data: data } : data),
        headers: { 'Content-Type' => 'application/json' }
      )
  end

  describe 'class configuration' do
    it 'registers a read-only tool in the observability toolset', :aggregate_failures do
      metadata = described_class.version_metadata('0.1.0')

      expect(metadata[:toolset]).to eq(:observability)
      expect(metadata[:annotations]).to eq(
        { title: 'List observability fields', readOnlyHint: true, idempotentHint: true, openWorldHint: false }
      )
    end

    it 'requires signal and accepts the shared project and group identifiers', :aggregate_failures do
      schema = described_class.version_metadata('0.1.0')[:input_schema]

      expect(schema[:required]).to eq(['signal'])
      expect(schema[:properties].keys)
        .to contain_exactly(:url, :project_id, :group_id, :signal, :field_key, :search, :metric_name, :limit)
      expect(schema[:properties][:signal][:enum]).to eq(%w[logs traces metrics])
      expect(schema[:properties][:limit]).to include(minimum: 1, maximum: 200)
    end
  end

  describe '#available?' do
    where(:available_to, :flag_enabled, :available) do
      ref(:reporter)  | true  | true
      nil             | true  | false
      ref(:developer) | false | false
    end

    with_them do
      before do
        stub_feature_flags(mcp_observability_tools: flag_enabled)
      end

      it { expect(service.available?(available_to)).to be(available) }
    end
  end

  describe '#governed_containers' do
    def governed(arguments)
      service.governed_containers(arguments.with_indifferent_access)
    end

    where(:user, :id_key, :resource, :containers) do
      ref(:developer)         | :project_id | ref(:project)     | [ref(:group), ref(:project)]
      ref(:developer)         | :group_id   | ref(:subgroup)    | [ref(:subgroup), ref(:group)]
      ref(:developer)         | :group_id   | ref(:unset_group) | [ref(:unset_group)]
      ref(:reporter)          | :project_id | ref(:project)     | [ref(:project)]
      ref(:project_developer) | :project_id | ref(:project)     | [ref(:project)]
    end

    with_them do
      it 'governs by the named resource, and by the setting group when the user can read it' do
        expect(governed({ id_key => resource.full_path, signal: 'logs' }).containers)
          .to match_array(containers)
      end
    end

    context 'when the mcp_observability_tools flag is disabled' do
      before do
        stub_feature_flags(mcp_observability_tools: false)
      end

      it 'governs by no container, so the call gets the usual unauthorized error' do
        expect(governed({ project_id: project.full_path, signal: 'logs' })).to be_none
      end
    end
  end

  describe '#execute' do
    context 'when listing field names' do
      it 'returns de-duplicated field names from the instance that covers the project', :aggregate_failures do
        stub_instance(keys_url, keys_data)

        result = execute({ project_id: project.full_path, signal: 'logs' })

        expect(result[:isError]).to be(false)
        expect(result[:structuredContent]).to eq(
          signal: 'logs',
          keys: [
            { name: 'service.name', context: 'resource', data_type: 'string' },
            { name: 'http.response.status_code', context: 'attribute', data_type: 'int64' }
          ],
          complete: true,
          metadata: { group: group.full_path }
        )
        expect(a_request(:get, keys_url).with(query: { signal: 'logs', limit: '50' })).to have_been_made
      end

      it 'passes search, metric name, and limit to the instance' do
        stub_instance(keys_url, keys_data)

        execute({ group_id: group.full_path, signal: 'metrics', search: 'http', metric_name: 'http.server.duration',
                  limit: 5 })

        expect(a_request(:get, keys_url)
          .with(query: { signal: 'metrics', searchText: 'http', metricName: 'http.server.duration', limit: '5' }))
          .to have_been_made
      end

      it 'truncates field names and attributes from the instance', :aggregate_failures do
        stub_instance(keys_url, { 'keys' => { 'a' => [
          { 'name' => 'n' * 300, 'fieldContext' => 'c' * 300, 'fieldDataType' => 'string', 'unit' => 'u' * 300 },
          { 'name' => { 'nested' => 'x' * 300 } }
        ] } })

        keys = execute({ project_id: project.full_path, signal: 'logs' })[:structuredContent][:keys]

        expect(keys.first).to eq(
          name: "#{'n' * 253}...", context: "#{'c' * 253}...", data_type: 'string', unit: "#{'u' * 253}..."
        )
        expect(keys.last[:name]).to be_a(String).and(have_attributes(length: 256))
      end

      context 'when the instance returns more field names than the limit and says it is complete' do
        where(:limit, :names, :complete) do
          1 | %w[service.name]                           | false
          2 | %w[service.name http.response.status_code] | true
        end

        with_them do
          it 'caps field names at the limit and reports whether any were dropped', :aggregate_failures do
            stub_instance(keys_url, keys_data)

            result = execute({ project_id: project.full_path, signal: 'logs', limit: limit })

            expect(result[:structuredContent][:keys].pluck(:name)).to eq(names)
            expect(result[:structuredContent][:complete]).to be(complete)
          end
        end
      end

      it 'accepts a GitLab URL' do
        stub_instance(keys_url, keys_data)

        result = execute({ url: Gitlab::Routing.url_helpers.project_url(project), signal: 'traces' })

        expect(result[:isError]).to be(false)
      end

      context 'when the instance returns malformed data' do
        let(:entries_without_names) do
          { 'keys' => { 'service.name' => ['service.name', { 'fieldContext' => 'resource' },
            { 'name' => 'service.name' }] } }
        end

        where(:data, :keys) do
          ref(:entries_without_names)    | [{ name: 'service.name' }]
          { 'keys' => ['service.name'] } | []
          ['service.name']               | []
        end

        with_them do
          it 'returns only the well-formed field names', :aggregate_failures do
            stub_instance(keys_url, data)

            result = execute({ project_id: project.full_path, signal: 'logs' })

            expect(result[:isError]).to be(false)
            expect(result[:structuredContent]).to include(keys: keys, complete: false)
          end
        end
      end
    end

    context 'when listing the values of a field' do
      it 'returns the observed values', :aggregate_failures do
        stub_instance(values_url, {
          'values' => {
            'stringValues' => ['checkout', 'x' * 300],
            'numberValues' => [200],
            'relatedValues' => ['cart']
          },
          'complete' => false
        })

        result = execute({ project_id: project.full_path, signal: 'logs', field_key: 'service.name' })

        expect(result[:structuredContent]).to eq(
          signal: 'logs',
          field_key: 'service.name',
          values: ['checkout', "#{'x' * 253}...", 200],
          complete: false,
          metadata: { group: group.full_path }
        )
        expect(a_request(:get, values_url).with(query: hash_including(name: 'service.name'))).to have_been_made
      end

      it 'keeps numbers, booleans, and nulls, and turns other values into truncated strings' do
        stub_instance(values_url, { 'values' => {
          'stringValues' => [{ 'nested' => 'x' * 300 }, nil],
          'numberValues' => [1.5],
          'boolValues' => [false]
        } })

        result = execute({ project_id: project.full_path, signal: 'logs', field_key: 'service.name' })

        expect(result[:structuredContent][:values]).to match_array([a_string_ending_with('...'), nil, 1.5, false])
      end

      context 'when the instance says the values are complete' do
        where(:limit, :values, :complete) do
          2 | ['checkout', 200]        | false
          4 | ['checkout', 200, false] | true
        end

        with_them do
          it 'caps values at the limit and reports whether any were dropped', :aggregate_failures do
            stub_instance(values_url, {
              'values' => { 'stringValues' => %w[checkout], 'numberValues' => [200], 'boolValues' => [false] },
              'complete' => true
            })

            result = execute({ project_id: project.full_path, signal: 'logs', field_key: 'service.name',
              limit: limit })

            expect(result[:structuredContent]).to include(values: values, complete: complete)
          end
        end
      end

      context 'when the instance returns malformed data' do
        where(data: [{ 'values' => ['checkout'] }, ['checkout']])

        with_them do
          it 'returns no values', :aggregate_failures do
            stub_instance(values_url, data)

            result = execute({ project_id: project.full_path, signal: 'logs', field_key: 'service.name' })

            expect(result[:isError]).to be(false)
            expect(result[:structuredContent]).to include(values: [], complete: false)
          end
        end
      end
    end

    context 'when more than one of url, project_id, and group_id is given' do
      it 'returns a bad request error', :aggregate_failures do
        result = execute({ project_id: project.full_path, group_id: group.full_path, signal: 'logs' })

        expect(result[:isError]).to be(true)
        expect(result[:reason]).to eq(Mcp::Tools::Base::Response::Reason::BAD_REQUEST)
      end
    end

    context 'when no group above the resource has Observability set up' do
      context 'when the user can read Observability there' do
        where(:user, :id_key, :resource) do
          ref(:developer) | :project_id | ref(:unset_project)
          ref(:developer) | :group_id   | ref(:unset_group)
          ref(:owner)     | :project_id | ref(:personal_project)
        end

        with_them do
          it 'says Observability is not set up, without calling an instance', :aggregate_failures do
            result = execute({ id_key => resource.full_path, signal: 'logs' })

            expect(result[:isError]).to be(true)
            expect(result[:reason]).to eq(Mcp::Tools::Base::Response::Reason::NOT_FOUND)
            expect(result[:content].first[:text]).to include(not_set_up_message)
            expect(a_request(:any, /gitlab-o11y/)).not_to have_been_made
          end
        end
      end

      context 'when the user cannot read Observability there' do
        where(:user, :resource, :flag_enabled) do
          ref(:developer)         | ref(:unset_project)    | false
          ref(:developer)         | ref(:public_project)   | true
          ref(:project_developer) | ref(:unset_project)    | true
          ref(:developer)         | ref(:personal_project) | true
        end

        with_them do
          before do
            stub_feature_flags(mcp_observability_tools: flag_enabled)
          end

          it 'returns the same error as a resource that has Observability set up' do
            result = execute({ project_id: resource.full_path, signal: 'logs' })

            expect(result[:reason]).to eq(Mcp::Tools::Base::Response::Reason::UNAUTHORIZED)
          end
        end
      end
    end

    context 'when Observability is set up on a personal namespace' do
      let_it_be(:personal_owner) { create(:user, :with_namespace) }
      let_it_be(:configured_project) { create(:project, :public, namespace: personal_owner.namespace) }

      before_all do
        create(:observability_group_o11y_setting, group: personal_owner.namespace,
          o11y_service_url: 'https://personal.gitlab-o11y.com')
      end

      context 'when the user owns the project' do
        let(:user) { personal_owner }

        it 'says personal namespaces are not supported, without calling an instance', :aggregate_failures do
          result = execute({ project_id: configured_project.full_path, signal: 'logs' })

          expect(result[:reason]).to eq(Mcp::Tools::Base::Response::Reason::NOT_FOUND)
          expect(result[:content].first[:text]).to include('Observability tools do not support personal namespaces yet')
          expect(a_request(:any, /gitlab-o11y/)).not_to have_been_made
        end
      end

      context 'when the user is not a member of the project' do
        it 'returns the same error as a project that has Observability set up' do
          result = execute({ project_id: configured_project.full_path, signal: 'logs' })

          expect(result[:reason]).to eq(Mcp::Tools::Base::Response::Reason::UNAUTHORIZED)
        end
      end
    end

    context 'when the call is not allowed on the group that owns the instance' do
      where(:user, :mcp_tools_enabled, :observability_enabled, :token_factory) do
        ref(:reporter)          | true  | true  | :personal_access_token
        ref(:project_developer) | true  | true  | :personal_access_token
        ref(:developer)         | false | true  | :personal_access_token
        ref(:developer)         | true  | false | :personal_access_token
        ref(:developer)         | true  | true  | :granular_pat
      end

      with_them do
        before do
          stub_feature_flags(mcp_observability_tools: mcp_tools_enabled,
            observability_sass_features: observability_enabled)
          service.set_cred(current_user: user, access_token: create(token_factory, user: user))
        end

        it 'returns an unauthorized error without calling the instance', :aggregate_failures do
          result = execute({ project_id: project.full_path, signal: 'logs' })

          expect(result[:isError]).to be(true)
          expect(result[:reason]).to eq(Mcp::Tools::Base::Response::Reason::UNAUTHORIZED)
          expect(a_request(:any, /gitlab-o11y/)).not_to have_been_made
        end
      end
    end

    context 'with a fine-grained token that can read Observability data' do
      where(:boundary, :allowed) do
        :group    | true
        :subgroup | false
        :project  | false
      end

      with_them do
        it 'runs only with a token scoped to the group that owns the instance', :aggregate_failures do
          stub_instance(keys_url, keys_data)
          token = create(:granular_pat, user: user, boundary: Authz::Boundary.for(public_send(boundary)),
            permissions: [:read_observability_data])
          service.set_cred(current_user: user, access_token: token)

          result = execute({ project_id: project.full_path, signal: 'logs' })

          expect(result[:isError]).to be(!allowed)
          expect(a_request(:get, keys_url).with(query: hash_including({}))).to have_been_made.times(allowed ? 1 : 0)
        end
      end
    end

    context 'when the instance rejects the request' do
      it 'returns the instance error with a matching reason', :aggregate_failures do
        stub_instance(keys_url, { status: 'error', error: { message: 'token expired' } }, status: 401)

        result = execute({ project_id: project.full_path, signal: 'logs' })

        expect(result[:isError]).to be(true)
        expect(result[:reason]).to eq(Mcp::Tools::Base::Response::Reason::UNAUTHORIZED)
        expect(result[:content].first[:text]).to eq('Observability request failed: token expired')
      end

      it 'truncates a long instance error message' do
        stub_instance(keys_url, { status: 'error', error: { message: 'x' * 300 } }, status: 400)

        result = execute({ project_id: project.full_path, signal: 'logs' })

        expect(result[:content].first[:text]).to eq("Observability request failed: #{'x' * 253}...")
      end
    end

    context 'when the instance cannot be reached' do
      it 'returns an error', :aggregate_failures do
        stub_request(:get, /gitlab-o11y/).to_raise(Errno::ECONNREFUSED)

        result = execute({ project_id: project.full_path, signal: 'logs' })

        expect(result[:isError]).to be(true)
        expect(result[:reason]).to eq(Mcp::Tools::Base::Response::Reason::ERROR)
      end
    end

    context 'when the user is rate limited' do
      before do
        allow(Gitlab::ApplicationRateLimiter).to receive(:throttled?).and_call_original
        allow(Gitlab::ApplicationRateLimiter).to receive(:throttled?)
          .with(:observability_mcp_query, scope: { user: user }).and_return(true)
      end

      it 'returns a rate limited error without calling the instance', :aggregate_failures do
        result = execute({ project_id: project.full_path, signal: 'logs' })

        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include('observability_mcp_query')
        expect(a_request(:any, /gitlab-o11y/)).not_to have_been_made
      end
    end
  end

  describe 'granular token authorization' do
    let(:current_user) { developer }
    let(:boundary_resource) { group }
    let(:tool_params) do
      { name: 'list_observability_fields', arguments: { project_id: project.full_path, signal: 'logs' } }
    end

    before do
      stub_instance(keys_url, keys_data)
    end

    it_behaves_like 'an MCP custom tool authorizing granular tokens', :read_observability_portal
  end
end
