# frozen_string_literal: true

require 'spec_helper'
require_relative '../../../../../tooling/lib/tooling/rate_limit/endpoints_report'

RSpec.describe Tooling::RateLimit::EndpointsReport, feature_category: :rate_limiting do
  subject(:report) { described_class.new }

  def rule(name, match)
    Labkit::RateLimit::Rule.new(name: name, match: match, characteristics: [:ip], limit: 1, period: 60)
  end

  describe '#labkit_rules' do
    it 'classifies every fact of every Labkit request rule' do
      expect { report.labkit_rules }.not_to raise_error
    end

    it 'leaves out skip rules and generic rules' do
      names = report.labkit_rules.pluck(:name)

      expect(names).to include('rack:unauthenticated_files_api', 'rack:authenticated_packages_api')
      expect(names).not_to include('rack:authenticated_api', 'rack:authenticated_web', 'rack:bypass_header')
    end
  end

  describe '#rule_kind' do
    using RSpec::Parameterized::TableSyntax

    where(:name, :match, :kind) do
      'files' | { requester_id: /./, path: %r{\A/api/v4/files} } | :specific
      'one_path' | { requester_id: /./, path: '/api/v4/foo' } | :specific
      'path_list' | { requester_id: /./, path: { oneOf: ['/api/v4/foo'] } } | :specific
      'empty_path_list' | { requester_id: /./, path: { oneOf: [] } } | :generic
      'not_path' | { requester_id: /./, path: { ne: '/api/v4/foo' } } | :generic
      'packages' | { setting_authenticated_packages: true, packages_api: true } | :specific
      'web' | { web_or_frontend: true, path: { nre: /git/ } } | :generic
      'authenticated_api' | { requester_id: /./, path: %r{\A/api/} } | :generic
      'git_project' | { authenticated_git_http_project: /./, git_http_non_lfs: true } | :depends_on_request
      'deprecated_api' | { requester_id: /./, deprecated: true } | :depends_on_request
    end

    with_them do
      it { expect(report.rule_kind(rule(name, match))).to eq(kind) }
    end

    it 'raises for a fact it does not know' do
      expect { report.rule_kind(rule('new_rule', { new_fact: true })) }
        .to raise_error(ArgumentError, /new_rule matches facts the report does not classify: \[:new_fact\]/)
    end

    it 'raises for a matcher type it does not know' do
      matcher = instance_double(Labkit::RateLimit::Matcher, type: :new_type)
      new_rule = instance_double(Labkit::RateLimit::Rule, name: 'new_rule', match: { path: matcher })

      expect { report.rule_kind(new_rule) }.to raise_error(ArgumentError, 'Unknown matcher type :new_type')
    end
  end

  describe '#graphql_rules' do
    it 'lists a rule that matches a GraphQL fact as true, and not one that matches it as false' do
      allow(report).to receive(:prefixed_rules).and_return([
        ['plan:graphql_per_ip', rule('graphql_per_ip', { anonymous_graphql_enforced: true })],
        ['plan:per_ip', rule('per_ip', { anonymous_graphql_enforced: false })]
      ])

      expect(report.graphql_rules).to eq(['plan:graphql_per_ip'])
    end
  end

  describe 'constants that hold a BasicObject' do
    it 'skips them instead of raising' do
      stub_const('EndpointsReportBasicObject', BasicObject.new)
      node = Prism.parse('EndpointsReportBasicObject').value.statements.body.first

      expect(report.send(:const_for, node, [__FILE__, __LINE__], described_class)).to be_nil
    end
  end

  describe 'helpers' do
    describe '#mode' do
      it 'is depends_on_request when every limit needs the request' do
        row = { limits: Set['rack:git'], request_dependent: Set['rack:git'] }

        expect(report.send(:mode, row)).to eq('depends_on_request')
      end
    end

    describe '#add_rack_limits' do
      it 'tries GET and POST for a route with no verb, and marks request dependent rules' do
        allow(report).to receive(:labkit_rules).and_return([{ name: 'rack:git', kind: :depends_on_request, match: {} }])
        row = { limits: Set.new, request_dependent: Set.new }

        report.send(:add_rack_limits, row, '', '/x1')

        expect(row).to eq(limits: Set['rack:git'], request_dependent: Set['rack:git'])
      end
    end

    describe '#sample_path' do
      it 'fills segments when the route has no requirements' do
        expect(report.send(:sample_path, '/a/:id', nil)).to eq('/a/x1')
      end
    end

    describe '#condition_holds?' do
      let(:action_stub) { described_class::ActionStub.new('show') }

      it 'evaluates a proc against the stub' do
        expect(report.send(:condition_holds?, proc { |s| s.action_name == 'show' }, action_stub)).to be(true)
        expect(report.send(:condition_holds?, proc { |s| s.action_name == 'index' }, action_stub)).to be(false)
      end

      it 'evaluates a lambda with no parameters on the stub' do
        expect(report.send(:condition_holds?, -> { action_name == 'show' }, action_stub)).to be(true)
        expect(report.send(:condition_holds?, -> { action_name == 'index' }, action_stub)).to be(false)
      end

      it 'keeps the callback when the condition cannot be evaluated' do
        expect(report.send(:condition_holds?, :signed_in?, action_stub)).to be(true)
        expect(report.send(:condition_holds?, proc { raise ArgumentError }, action_stub)).to be(true)
      end
    end

    describe '#controller_keys' do
      it 'skips a callback object, which has no source to read' do
        callback = Class.new { def before(_controller); end }.new
        controller = Class.new(ActionController::Metal) do
          include AbstractController::Callbacks

          before_action callback

          def show; end
        end

        expect(report.send(:controller_keys, controller, :show)).to eq(Set.new)
      end
    end

    describe '#grape_keys' do
      it 'reads no keys from an endpoint with no source block' do
        setting = Struct.new(:namespace_stackable).new(Hash.new([]))
        endpoint = Struct.new(:source, :inheritable_setting) { def build_helpers; end }.new(nil, setting)

        expect(report.send(:grape_keys, Struct.new(:app).new(endpoint))).to eq(Set.new)
      end
    end

    describe '#keys_at' do
      before do
        stub_const('EndpointsReportKey', :raw_blob)
        stub_const('EndpointsReportService', Class.new do
          def self.rate_limiter_scoped_and_keyed
            Struct.new(:key).new(:raw_blob)
          end

          def execute; end
        end)
        stub_const('EndpointsReportCaller', Class.new do
          def constant_key
            check_rate_limit!(EndpointsReportKey)
          end

          def scoped_service
            EndpointsReportService.new.execute
          end

          def skipped_service
            EndpointsReportService.new.execute_without_rate_limiting
          end

          def assigned_skipped_service
            service = EndpointsReportService.new
            service.execute_without_rate_limiting
          end

          def method_key
            check_rate_limit!(limit_key)
          end

          def limit_key
            :raw_blob
          end

          def dynamic_key(key)
            check_rate_limit!(key)
            check_rate_limit!(missing_key_method)
            check_rate_limit!(self.class.key_name)
          end

          def pagination_key(scope)
            check_rate_limit!(:offset_pagination_count_cache_write, scope: scope)
          end
        end)
      end

      def keys_in(method_name)
        location = EndpointsReportCaller.instance_method(method_name).source_location

        report.send(:keys_at, location, EndpointsReportCaller)
      end

      it 'reads a key held in a constant' do
        expect(keys_in(:constant_key)).to eq(Set[:raw_blob])
      end

      it 'reads a key returned by a method' do
        expect(keys_in(:method_key)).to eq(Set[:raw_blob])
      end

      it 'reads the key a service declares when it is built' do
        expect(keys_in(:scoped_service)).to eq(Set[:raw_blob])
      end

      it 'skips the key of a service run without its rate limit' do
        expect(keys_in(:skipped_service)).to eq(Set.new)
        expect(keys_in(:assigned_skipped_service)).to eq(Set.new)
      end

      it 'follows super from a prepended override into the body it overrides' do
        stub_const('EndpointsReportBase', Class.new do
          def execute
            check_rate_limit!(:raw_blob)
          end
        end)
        stub_const('EndpointsReportOverride', Module.new do
          def execute
            track_call
            super
          end
        end)
        EndpointsReportBase.prepend(EndpointsReportOverride)
        location = EndpointsReportOverride.instance_method(:execute).source_location

        expect(report.send(:keys_at, location, EndpointsReportBase)).to eq(Set[:raw_blob])
      end

      it 'finds nothing behind super at the top of the chain' do
        stub_const('EndpointsReportTop', Class.new do
          def execute
            track_call
            super
          end
        end)
        location = EndpointsReportTop.instance_method(:execute).source_location

        expect(report.send(:keys_at, location, EndpointsReportTop)).to eq(Set.new)
      end

      it 'does not follow super from a method outside the context chain' do
        stub_const('EndpointsReportLimited', Class.new do
          def execute
            check_rate_limit!(:raw_blob)
          end
        end)
        stub_const('EndpointsReportChild', Class.new(EndpointsReportLimited) do
          def execute
            track_call
            super
          end
        end)
        stub_const('EndpointsReportOther', Module.new do
          def execute
            track_call
            super
          end
        end)
        location = EndpointsReportOther.instance_method(:execute).source_location

        expect(report.send(:keys_at, location, EndpointsReportChild)).to eq(Set.new)
      end

      it 'counts a limiter call whose key it cannot read as dynamic' do
        expect(keys_in(:dynamic_key)).to eq(Set.new)
        expect(report.instance_variable_get(:@dynamic_call_sites).size).to eq(3)
      end

      it 'does not count a limiter call for a key that never limits a request' do
        expect(keys_in(:pagination_key)).to eq(Set.new)
        expect(report.instance_variable_get(:@dynamic_call_sites)).to be_empty
      end

      it 'finds a key on a short path after a longer path to the same method was cut by the depth limit' do
        stub_const('EndpointsReportChain', Class.new do
          def root
            a1
            d
          end

          def a1
            a2
          end

          def a2
            a3
          end

          def a3
            a4
          end

          def a4
            d
          end

          def d
            e
          end

          def e
            check_rate_limit!(:raw_blob)
          end
        end)
        location = EndpointsReportChain.instance_method(:root).source_location

        expect(report.send(:keys_at, location, EndpointsReportChain)).to eq(Set[:raw_blob])
      end

      it 'reads nothing outside the repository' do
        expect(report.send(:keys_at, ['/elsewhere/file.rb', 1], EndpointsReportCaller)).to eq(Set.new)
      end
    end

    describe '#graphql_keys' do
      it 'reads the key: option of the base field extension and RATE_LIMIT_KEY of a subclass' do
        files = [
          'field :a, extensions: [::Gitlab::Graphql::Limit::FieldCallRateLimit => { key: :raw_blob, threshold: 20 }]',
          'field :b, extensions: [::Gitlab::Graphql::Limit::ParticipantFieldsRateLimit]'
        ].map { |source| Tempfile.new(%w[field .rb]).tap { |file| file.write(source) }.tap(&:close) }
        allow(Dir).to receive(:[]).and_call_original
        allow(Dir).to receive(:[]).with(Rails.root.join('{,ee/}app/graphql/**/*.rb')).and_return(files.map(&:path))

        expect(report.send(:graphql_keys)).to eq(Set[:raw_blob, :graphql_participant_fields])
      ensure
        files&.each(&:unlink)
      end
    end

    describe '#constant_name' do
      it 'is nil for a constant path with a dynamic part' do
        node = Prism.parse('foo::Bar').value.statements.body.first

        expect(report.send(:constant_name, node)).to be_nil
      end
    end
  end

  describe '#rows' do
    let(:files_endpoint) { 'POST /api/:version/projects/:id/repository/files/:file_path' }

    before do
      routes = Gitlab::RequestEndpoints.all_api_endpoints
      allow(Gitlab::RequestEndpoints).to receive_messages(
        all_api_endpoints: routes.select { |route| API::Base.endpoint_id_for_route(route) == files_endpoint },
        all_controller_actions: [[Projects::RawController, 'show'], [AbuseReportsController, 'add_category']]
      )
    end

    # One example, because building the rows scans every GraphQL file.
    it 'lists the specific limits of each endpoint from real code, as CSV with a summary', :aggregate_failures do
      expect(report.rows).to include(
        {
          endpoint_id: files_endpoint, feature_category: :source_code_management, mode: 'specific',
          specific_limits: 'arl:user_large_commit_request;rack:authenticated_files_api;rack:unauthenticated_files_api'
        },
        {
          endpoint_id: 'Projects::RawController#show', feature_category: :source_code_management, mode: 'specific',
          specific_limits: 'arl:raw_blob;arl:raw_blob_unauthenticated'
        },
        {
          endpoint_id: 'AbuseReportsController#add_category', feature_category: :insider_threat,
          mode: 'generic_only', specific_limits: ''
        },
        a_hash_including(endpoint_id: 'GraphqlController#execute', specific_limits: /arl:graphql_participant_fields/)
      )
      expect(report.to_csv.lines.first).to eq("endpoint_id,feature_category,specific_limits,mode\n")
      expect(report.summary).to include('Endpoints: 4', 'specific: 3', 'generic_only: 1', described_class::KNOWN_LIMITS)
    end
  end
end
