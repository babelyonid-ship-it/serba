# frozen_string_literal: true

require 'spec_helper'

RSpec.describe OfflineEgressGuard, feature_category: :ai_gateway_services do
  let(:cloud_url) { 'https://cloud.gitlab.com/ai' }
  let(:offline_license) { build_stubbed(:license, data: build(:gitlab_license, :offline).export) }
  let(:online_license) { build_stubbed(:license, data: build(:gitlab_license, :online).export) }

  describe '.check!' do
    context 'with an offline cloud licence' do
      before do
        allow(License).to receive(:current).and_return(offline_license)
      end

      it 'raises for a cloud host, naming the url and this example' do
        expect { described_class.check!(cloud_url, 'test source') }
          .to raise_error(described_class::OfflineEgressError, /#{cloud_url}.*test source.*offline_egress_guard_spec/)
      end

      it 'names the offline licence in the message' do
        expect { described_class.check!(cloud_url, 'test source') }
          .to raise_error(described_class::OfflineEgressError, /offline cloud licence/)
      end

      it 'is not swallowed by a rescue of StandardError' do
        expect do
          described_class.check!(cloud_url, 'test source')
        rescue StandardError
          nil
        end.to raise_error(described_class::OfflineEgressError)
      end

      it 'raises for a host without a scheme' do
        expect { described_class.check!('customers.gitlab.com:443', 'test source') }
          .to raise_error(described_class::OfflineEgressError)
      end

      it 'raises for a runway host' do
        expect { described_class.check!('https://aigw.runway.gitlab.net', 'test source') }
          .to raise_error(described_class::OfflineEgressError)
      end

      it 'returns a url on a host that is not a cloud host' do
        expect(described_class.check!('http://aigw.example.test:5052', 'test source'))
          .to eq('http://aigw.example.test:5052')
      end

      it 'ignores an empty url' do
        expect(described_class.check!(nil, 'test source')).to be_nil
      end

      it 'allows a cloud host when the example is tagged', :allow_offline_egress do
        expect(described_class.check!(cloud_url, 'test source')).to eq(cloud_url)
      end
    end

    context 'with an online cloud licence' do
      before do
        allow(License).to receive(:current).and_return(online_license)
      end

      it 'returns a cloud url' do
        expect(described_class.check!(cloud_url, 'test source')).to eq(cloud_url)
      end
    end

    context 'without a licence' do
      before do
        allow(License).to receive(:current).and_return(nil)
      end

      it 'returns a cloud url' do
        expect(described_class.check!(cloud_url, 'test source')).to eq(cloud_url)
      end
    end

    context 'with the version check' do
      let(:version_url) { Gitlab::TelemetryEndpoint.default_url }

      it 'returns the version url while the check is enabled' do
        stub_application_setting(version_check_enabled: true)

        expect(described_class.check!(version_url, 'test source')).to eq(version_url)
      end

      it 'raises for the version url while the check is disabled, naming the version check and not the licence' do
        stub_application_setting(version_check_enabled: false)

        expect { described_class.check!(version_url, 'test source') }
          .to raise_error(described_class::OfflineEgressError, /version check off/) do |error|
            expect(error.message).not_to include('licence')
          end
      end

      it 'returns the version url for an http request while the check is disabled, as Service Ping uses it' do
        stub_application_setting(version_check_enabled: false)

        expect(described_class.check!(version_url, 'test source', via: 'http')).to eq(version_url)
      end
    end
  end

  describe '.resolver_for' do
    let(:resolver) do
      Class.new do
        def self.cloud_connector_url
          'https://cloud.gitlab.com/ai'
        end

        def self.cloud_connected_url(user:)
          "https://cloud.gitlab.com/workflow/#{user}"
        end
      end
    end

    before do
      resolver.singleton_class.prepend(described_class.resolver_for(%i[cloud_connector_url]))
    end

    it 'raises when the wrapped method returns a cloud url on an offline licence' do
      allow(License).to receive(:current).and_return(offline_license)

      expect { resolver.cloud_connector_url }.to raise_error(described_class::OfflineEgressError)
    end

    it 'leaves a method that was not named unwrapped' do
      allow(License).to receive(:current).and_return(offline_license)

      expect(resolver.cloud_connected_url(user: 1)).to eq('https://cloud.gitlab.com/workflow/1')
    end

    it 'defines only the named methods, so respond_to? matches the target' do
      expect(resolver).not_to respond_to(:version_check_url)
      expect(resolver).not_to respond_to(:cloud_connector_auth_url)
    end

    it 'returns the url unchanged on an online licence' do
      allow(License).to receive(:current).and_return(online_license)

      expect(resolver.cloud_connector_url).to eq('https://cloud.gitlab.com/ai')
    end
  end

  describe 'a call in a hook that runs before any example' do
    before(:context) do
      described_class.track_groups = true
      described_class.install_group_tracking!
    end

    after(:context) do
      described_class.track_groups = nil
    end

    def hook_outcome
      RSpec::Mocks.with_temporary_scope do
        allow(described_class).to receive(:offline?).and_return(true)

        begin
          described_class.check!('https://cloud.gitlab.com/ai', 'test source')
        rescue Exception => e # rubocop:disable Lint/RescueException -- OfflineEgressError is not a StandardError
          e
        end
      end
    end

    # rubocop:disable RSpec/InstanceVariable -- a plain before_all keeps its state in an instance variable
    context 'when the example group is tagged', :allow_offline_egress do
      let_it_be(:let_it_be_outcome) { hook_outcome }

      before_all { @before_all_outcome = hook_outcome }

      it 'lets a call in before_all through' do
        expect(@before_all_outcome).to eq('https://cloud.gitlab.com/ai')
      end

      it 'lets a call in let_it_be through' do
        expect(let_it_be_outcome).to eq('https://cloud.gitlab.com/ai')
      end
    end

    # rubocop:enable RSpec/InstanceVariable

    context 'when the context hooks finish' do
      let(:runner) do
        Class.new do
          def self.metadata
            { allow_offline_egress: true }
          end

          def self.run_before_context_hooks(_example_group_instance)
            OfflineEgressGuard.group_metadata
          end
        end
      end

      it 'records the group while they run and forgets it afterwards', :aggregate_failures do
        runner.singleton_class.prepend(described_class::GroupTracking)

        expect(runner.run_before_context_hooks(nil)).to eq(allow_offline_egress: true)
        expect(described_class.group_metadata).to be_nil
      end
    end

    context 'when the call comes from a thread with no example or group' do
      it 'says so instead of naming a hook, and does not suggest a tag', :aggregate_failures do
        message = Thread.new { hook_outcome }.value.message

        expect(message).to include("a thread other than the example's")
        expect(message).not_to include('a hook of the group', 'tag it :allow_offline_egress')
      end
    end

    context 'when the example group is not tagged' do
      let_it_be(:outcome) { hook_outcome }

      it 'raises for a call in a hook, naming the group' do
        expect(outcome).to be_a(described_class::OfflineEgressError)
        expect(outcome.message).to match(/a hook of the group at .*offline_egress_guard_spec/)
      end
    end
  end

  describe '.enabled?' do
    it 'is off when the variable is unset' do
      stub_env('OFFLINE_EGRESS_GUARD', nil)

      expect(described_class.enabled?).to be(false)
    end

    it 'is on when the variable is 1' do
      stub_env('OFFLINE_EGRESS_GUARD', '1')

      expect(described_class.enabled?).to be(true)
    end
  end

  describe '.install!' do
    it 'prepends the group tracking onto the example group runner' do
      allow(described_class).to receive_messages(install_resolvers!: nil, install_webmock!: nil)
      expect(RSpec::Core::ExampleGroup.singleton_class).to receive(:prepend).with(described_class::GroupTracking)

      described_class.install!
    end
  end

  describe '.install_webmock!' do
    around do |example|
      global_stubs = WebMock::StubRegistry.instance.global_stubs[:before_local_stubs]
      installed = global_stubs.dup
      described_class.install_webmock!

      example.run
    ensure
      global_stubs.replace(installed)
    end

    it 'raises for a stubbed request to a cloud host on an offline licence' do
      allow(License).to receive(:current).and_return(offline_license)
      stub_request(:get, cloud_url).to_return(status: 200)

      expect { Net::HTTP.get(URI(cloud_url)) }
        .to raise_error(described_class::OfflineEgressError, /GET cloud.gitlab.com/)
    end

    it 'lets a stubbed request to a cloud host through when the example is tagged', :allow_offline_egress do
      allow(License).to receive(:current).and_return(offline_license)
      stub_request(:get, cloud_url).to_return(status: 200, body: 'ok')

      expect(Net::HTTP.get(URI(cloud_url))).to eq('ok')
    end

    it 'lets a stubbed request to a cloud host through on an online licence' do
      allow(License).to receive(:current).and_return(online_license)
      stub_request(:get, cloud_url).to_return(status: 200, body: 'ok')

      expect(Net::HTTP.get(URI(cloud_url))).to eq('ok')
    end

    it 'lets a stubbed Service Ping request to the version host through while the version check is off' do
      stub_application_setting(version_check_enabled: false)
      url = "#{Gitlab::TelemetryEndpoint.default_url}/usage_data"
      stub_request(:post, url).to_return(status: 200, body: 'ok')

      expect(Net::HTTP.post(URI(url), '{}').body).to eq('ok')
    end
  end

  describe 'RESOLVER_METHODS' do
    it 'names only methods that each target defines' do
      described_class::RESOLVER_METHODS.each do |target, methods|
        expect(methods).to all(satisfy { |name| target.constantize.respond_to?(name) })
      end
    end
  end
end
