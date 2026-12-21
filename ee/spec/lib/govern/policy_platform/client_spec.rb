# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Govern::PolicyPlatform::Client, feature_category: :security_policy_management do
  let(:v1) { described_class::V1 }
  let(:organization_uuid) { '0193a0c2-7b1e-7cc0-8a4f-3b5c2d1e0f9a' }
  let(:parent) { "organizations/#{organization_uuid}" }
  let(:policy_name) { "#{parent}/policies/0193a0c2-7b1e-7cc0-8a4f-000000000001" }
  let(:organization) { build_stubbed(:organization, uuid: organization_uuid) }
  let(:user) { build_stubbed(:user) }
  let(:address) { 'policy.example.com:8080' }
  let(:secure) { false }

  let(:policy_stub) { instance_double(v1::PolicyService::Stub) }

  let(:expected_options) { { metadata: { 'authorization' => 'Bearer jwt-token' }, deadline: an_instance_of(Time) } }
  let(:policy_message) { v1::Policy.new(name: policy_name, display_name: 'Nightly freeze', version: 2, etag: '2') }

  subject(:client) { described_class.new(organization: organization, user: user) }

  before do
    described_class.reset_stubs!
    stub_const("#{described_class}::LOGGED_INSECURE_ADDRESSES", Concurrent::Set.new)

    allow(Govern::PolicyPlatform).to receive_messages(enabled?: true, address: address, secure?: secure)

    allow(v1::PolicyService::Stub).to receive(:new).and_return(policy_stub)

    allow(::CloudConnector::CachingKeyLoader).to receive(:private_jwk)
    allow(Govern::PolicyPlatform::Token).to receive_messages(for_user: 'jwt-token', for_fetch: 'jwt-token')
    allow(Gitlab::AppLogger).to receive(:info)
  end

  after do
    described_class.reset_stubs!
  end

  describe '#create_policy' do
    let(:response) { v1::CreatePolicyResponse.new(policy: policy_message) }

    it 'sends the parent, the converted policy and the request id', :aggregate_failures do
      expect(policy_stub).to receive(:create_policy) do |request, **options|
        expect(request.parent).to eq(parent)
        expect(request.request_id).to eq('request-1')
        expect(request.policy.display_name).to eq('Nightly freeze')
        expect(request.policy.trigger_key).to eq('deployment_requested')
        expect(request.policy.mode).to eq(:MODE_ENFORCE)
        expect(request.policy.rules.first.custom).to eq('deny contains msg if { false }')
        expect(options).to match(expected_options)

        response
      end

      policy = client.create_policy(
        { display_name: 'Nightly freeze', trigger_key: 'deployment_requested', mode: 'enforce',
          rules: [{ type: 'custom', value: 'deny contains msg if { false }' }] },
        request_id: 'request-1'
      )

      expect(policy).to eq(Govern::PolicyPlatform::Policy.from_message(policy_message))
    end

    it 'defaults the request id to a UUID' do
      expect(policy_stub).to receive(:create_policy) do |request, **|
        expect(request.request_id).to match(/\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/)

        response
      end

      client.create_policy({ display_name: 'Nightly freeze' })
    end
  end

  describe '#find_policy' do
    it 'gets the policy by name' do
      expect(policy_stub).to receive(:get_policy)
        .with(v1::GetPolicyRequest.new(name: policy_name), **expected_options)
        .and_return(v1::GetPolicyResponse.new(policy: policy_message))

      expect(client.find_policy(policy_name).name).to eq(policy_name)
    end
  end

  describe '#list_policies' do
    let(:response) do
      v1::ListPoliciesResponse.new(policies: [policy_message], next_page_token: 'next')
    end

    it 'sends the filter and cursor and returns a page', :aggregate_failures do
      expect(policy_stub).to receive(:list_policies) do |request, **|
        expect(request.parent).to eq(parent)
        expect(request.filter.owner_namespace_ids).to eq([1, 2])
        expect(request.filter.trigger_keys).to eq(%w[deployment_requested])
        expect(request.filter.lifecycle_states).to eq(%i[LIFECYCLE_STATE_DISABLED])
        expect(request.page_size).to eq(50)
        expect(request.page_token).to eq('cursor')

        response
      end

      page = client.list_policies(
        owner_namespace_ids: [1, 2], trigger_keys: %w[deployment_requested], lifecycle_states: %w[disabled],
        page_size: 50, page_token: 'cursor'
      )

      expect(page.items.map(&:name)).to eq([policy_name])
      expect(page.next_page_token).to eq('next')
    end

    it 'sends empty defaults and maps the last page to a nil cursor', :aggregate_failures do
      expect(policy_stub).to receive(:list_policies) do |request, **|
        expect(request.filter.to_h).to eq({})
        expect(request.page_size).to eq(0)
        expect(request.page_token).to eq('')

        v1::ListPoliciesResponse.new
      end

      page = client.list_policies

      expect(page.items).to be_empty
      expect(page).not_to be_next_page
    end
  end

  describe 'authentication' do
    let(:get_response) { v1::GetPolicyResponse.new(policy: policy_message) }

    before do
      allow(policy_stub).to receive_messages(
        get_policy: get_response,
        create_policy: v1::CreatePolicyResponse.new(policy: policy_message)
      )
    end

    context 'with a user' do
      it 'reads and writes with the user token', :aggregate_failures do
        client.find_policy(policy_name)
        client.create_policy({ display_name: 'Nightly freeze' })

        expect(Govern::PolicyPlatform::Token).to have_received(:for_user).with(user, organization: organization).twice
        expect(Govern::PolicyPlatform::Token).not_to have_received(:for_fetch)
      end

      it 'propagates a refusal to mint for the user without calling the service', :aggregate_failures do
        allow(Govern::PolicyPlatform::Token).to receive(:for_user)
          .and_raise(Govern::PolicyPlatform::Token::NotAMemberError, 'not a member')

        expect { client.find_policy(policy_name) }
          .to raise_error(Govern::PolicyPlatform::Token::NotAMemberError, 'not a member')
        expect(policy_stub).not_to have_received(:get_policy)
      end
    end

    context 'without a user' do
      let(:user) { nil }

      it 'reads with the fetch token', :aggregate_failures do
        client.find_policy(policy_name)

        expect(Govern::PolicyPlatform::Token).to have_received(:for_fetch).with(organization: organization)
        expect(Govern::PolicyPlatform::Token).not_to have_received(:for_user)
      end

      it 'refuses a write before calling the service', :aggregate_failures do
        expect { client.create_policy({ display_name: 'Nightly freeze' }) }
          .to raise_error(ArgumentError, /needs a user/)
        expect(policy_stub).not_to have_received(:create_policy)
      end
    end

    it 'raises NotConfigured when the instance has no signing key', :aggregate_failures do
      allow(::CloudConnector::CachingKeyLoader).to receive(:private_jwk)
        .and_raise(RuntimeError, 'Cloud Connector: no key found')

      expect { client.find_policy(policy_name) }
        .to raise_error(Govern::PolicyPlatform::NotConfigured, /could not mint a policy-platform token/)
      expect(policy_stub).not_to have_received(:get_policy)
    end

    it 'raises NotConfigured when the real key loader finds no key' do
      ::CloudConnector::CachingKeyLoader.instance_variable_set(:@jwk, nil)
      allow(::CloudConnector::CachingKeyLoader).to receive(:private_jwk).and_call_original
      allow(::CloudConnector::Keys).to receive(:current).and_return(nil)

      expect { client.find_policy(policy_name) }
        .to raise_error(Govern::PolicyPlatform::NotConfigured, /no key found/)
    end

    it 'propagates a key loader fault other than a bare RuntimeError' do
      allow(::CloudConnector::CachingKeyLoader).to receive(:private_jwk).and_raise(FrozenError, 'a bug')

      expect { client.find_policy(policy_name) }.to raise_error(FrozenError, 'a bug')
    end

    it 'propagates any other fault while minting the token' do
      allow(Govern::PolicyPlatform::Token).to receive(:for_user).and_raise(NoMethodError, 'a bug')

      expect { client.find_policy(policy_name) }.to raise_error(NoMethodError, 'a bug')
    end

    it 'mints a fresh token for every call' do
      2.times { client.find_policy(policy_name) }

      expect(Govern::PolicyPlatform::Token).to have_received(:for_user).twice
    end
  end

  describe 'error handling' do
    def find_raising(error)
      allow(policy_stub).to receive(:get_policy).and_raise(error)

      -> { client.find_policy(policy_name) }
    end

    def bad_request(*violations)
      bad_request = Google::Rpc::BadRequest.new(
        field_violations: violations.map { |field, description| { field: field, description: description } }
      )
      status = Google::Rpc::Status.new(
        code: GRPC::Core::StatusCodes::INVALID_ARGUMENT,
        message: 'invalid policy',
        details: [
          Google::Protobuf::Any.new(
            type_url: 'type.googleapis.com/google.rpc.BadRequest', value: Google::Rpc::BadRequest.encode(bad_request)
          )
        ]
      )

      GRPC::InvalidArgument.new('invalid policy', 'grpc-status-details-bin' => Google::Rpc::Status.encode(status))
    end

    it 'raises NotConfigured when the service is disabled' do
      allow(Govern::PolicyPlatform).to receive(:enabled?).and_return(false)

      expect { client.find_policy(policy_name) }.to raise_error(Govern::PolicyPlatform::NotConfigured)
    end

    it 'builds a ValidationError from BadRequest field violations', :aggregate_failures do
      grpc_error = bad_request(['policy.display_name', 'is required'], ['policy.rules', 'too many'])

      expect(&find_raising(grpc_error)).to raise_error(
        Govern::PolicyPlatform::ValidationError, 'policy.display_name: is required; policy.rules: too many'
      ) do |error|
        expect(error.field_violations).to eq([
          { field: 'policy.display_name', description: 'is required' },
          { field: 'policy.rules', description: 'too many' }
        ])
      end
    end

    it 'falls back to the status details when a detail cannot be parsed' do
      status = Google::Rpc::Status.new(
        code: GRPC::Core::StatusCodes::INVALID_ARGUMENT,
        details: [
          Google::Protobuf::Any.new(type_url: 'type.googleapis.com/google.rpc.BadRequest', value: "\xFF".b)
        ]
      )
      grpc_error = GRPC::InvalidArgument.new(
        'invalid policy', 'grpc-status-details-bin' => Google::Rpc::Status.encode(status)
      )

      expect(&find_raising(grpc_error)).to raise_error(Govern::PolicyPlatform::ValidationError, 'invalid policy')
    end

    it 'falls back to the status details without field violations' do
      expect(&find_raising(GRPC::InvalidArgument.new('bad page_token')))
        .to raise_error(Govern::PolicyPlatform::ValidationError, 'bad page_token')
    end

    where(:grpc_error, :error_class, :message) do
      [
        [GRPC::ResourceExhausted.new('busy'), Govern::PolicyPlatform::Unavailable, 'policy-platform is unavailable'],
        [GRPC::Internal.new('panic'), Govern::PolicyPlatform::Unavailable, 'policy-platform is unavailable'],
        [GRPC::Unknown.new('proxy'), Govern::PolicyPlatform::Unavailable, 'policy-platform is unavailable'],
        [GRPC::NotFound.new('gone'), Govern::PolicyPlatform::NotFound, 'gone'],
        [GRPC::AlreadyExists.new('taken'), Govern::PolicyPlatform::AlreadyExists, 'taken'],
        [GRPC::Aborted.new('stale etag'), Govern::PolicyPlatform::Conflict, 'stale etag'],
        [GRPC::PermissionDenied.new('nope'), Govern::PolicyPlatform::PermissionDenied, 'nope'],
        [GRPC::Unauthenticated.new('expired'), Govern::PolicyPlatform::EngineError, 'Unauthenticated: expired'],
        [GRPC::DeadlineExceeded.new('slow'), Govern::PolicyPlatform::Unavailable, 'policy-platform is unavailable']
      ]
    end

    with_them do
      before do
        stub_const("#{described_class}::RETRY_BASE_INTERVAL", 0)
      end

      it 'maps the status to a domain error and logs the gRPC error', :aggregate_failures do
        allow(Gitlab::AppJsonLogger).to receive(:info)

        expect(&find_raising(grpc_error)).to raise_error(error_class, message)
        expect(Gitlab::AppJsonLogger).to have_received(:info)
          .with(a_hash_including('error_type' => grpc_error.class.name))
      end
    end

    it 'keeps the status of a failed write, and does not try a temporary read error again', :aggregate_failures do
      allow(policy_stub).to receive(:create_policy).and_raise(GRPC::ResourceExhausted, 'too large')

      expect { client.create_policy({ display_name: 'Nightly freeze' }) }
        .to raise_error(Govern::PolicyPlatform::EngineError, 'ResourceExhausted: too large')
      expect(&find_raising(GRPC::Internal.new('panic'))).to raise_error(Govern::PolicyPlatform::Unavailable)
      expect(policy_stub).to have_received(:get_policy).once
    end

    context 'with a request protobuf cannot build' do
      where(:rpc, :arguments, :keywords) do
        [
          [:create_policy, [{ display_name: 42 }], {}],
          [:create_policy, [{ mode: 'loud' }], {}],
          [:list_policies, [], { lifecycle_states: ['bogus'] }]
        ]
      end

      with_them do
        it 'raises ValidationError without minting a token or calling the service', :aggregate_failures do
          expect { client.public_send(rpc, *arguments, **keywords) }
            .to raise_error(Govern::PolicyPlatform::ValidationError)
          expect(Govern::PolicyPlatform::Token).not_to have_received(:for_user)
          expect(Govern::PolicyPlatform::Token).not_to have_received(:for_fetch)
        end
      end
    end

    it 'maps an enum value newer than the stubs to EngineError' do
      policy_message.mode = 7
      allow(policy_stub).to receive(:get_policy).and_return(v1::GetPolicyResponse.new(policy: policy_message))

      expect { client.find_policy(policy_name) }
        .to raise_error(Govern::PolicyPlatform::EngineError, /unknown MODE_\* enum value 7/)
    end

    it 'maps a protobuf type error from converting the response to EngineError' do
      allow(policy_stub).to receive(:get_policy).and_return(v1::GetPolicyResponse.new(policy: policy_message))
      allow(Govern::PolicyPlatform::Policy).to receive(:from_message).and_raise(Google::Protobuf::TypeError, 'bad')

      expect { client.find_policy(policy_name) }
        .to raise_error(Govern::PolicyPlatform::EngineError, /unreadable response: bad/)
    end

    it 'maps a response that cannot be converted to EngineError' do
      policy_message.violation_details << v1::ViolationDetail.new(path: 'visibility', expected_json: '{not json')
      allow(policy_stub).to receive(:get_policy).and_return(v1::GetPolicyResponse.new(policy: policy_message))

      expect { client.find_policy(policy_name) }
        .to raise_error(Govern::PolicyPlatform::EngineError, /unreadable JSON/)
    end

    it 'gives every attempt its own deadline from the budget' do
      stub_const("#{described_class}::RETRY_BASE_INTERVAL", 0)
      deadlines = []

      freeze_time do
        first_deadline = described_class::BACKGROUND_READ_BUDGET.timeout_seconds.seconds.from_now

        allow(policy_stub).to receive(:get_policy) do |_request, deadline:, **|
          deadlines << deadline
          next v1::GetPolicyResponse.new(policy: policy_message) if deadlines.many?

          travel(1.second)
          raise GRPC::Unavailable, 'down'
        end

        client.find_policy(policy_name)

        expect(deadlines).to eq([first_deadline, first_deadline + 1.second])
      end
    end

    it 'counts the time spent minting the token against the deadline' do
      freeze_time do
        deadline = described_class::WRITE_BUDGET.timeout_seconds.seconds.from_now

        allow(Govern::PolicyPlatform::Token).to receive(:for_user) do
          travel(1.second)
          'jwt-token'
        end

        expect(policy_stub).to receive(:create_policy).with(anything, hash_including(deadline: deadline))
          .and_return(v1::CreatePolicyResponse.new(policy: policy_message))

        client.create_policy({ display_name: 'Nightly freeze' })
      end
    end

    context 'when serving a web request' do
      before do
        allow(::Gitlab::Runtime).to receive(:puma?).and_return(true)
      end

      it 'reads once with the request deadline', :aggregate_failures do
        freeze_time do
          allow(policy_stub).to receive(:get_policy).and_raise(GRPC::Unavailable, 'down')

          expect { client.find_policy(policy_name) }.to raise_error(Govern::PolicyPlatform::Unavailable)
          expect(policy_stub).to have_received(:get_policy)
            .with(anything, hash_including(deadline: described_class::WEB_REQUEST_READ_SECONDS.seconds.from_now))
            .once
        end
      end

      context 'with a request store', :request_store do
        let(:response) { v1::GetPolicyResponse.new(policy: policy_message) }

        it 'does not start the request deadline while the service is disabled', :aggregate_failures do
          allow(Govern::PolicyPlatform).to receive(:enabled?).and_return(false)

          expect { client.find_policy(policy_name) }.to raise_error(Govern::PolicyPlatform::NotConfigured)
          expect(::Gitlab::SafeRequestStore.exist?(described_class::WEB_REQUEST_DEADLINE_KEY)).to be(false)
        end

        it 'shares one deadline across every read of the request', :aggregate_failures do
          freeze_time do
            expected_deadline = described_class::WEB_REQUEST_READ_SECONDS.seconds.from_now
            allow(policy_stub).to receive(:get_policy).and_return(response)

            client.find_policy(policy_name)
            travel(2.seconds)
            described_class.new(organization: organization, user: user).find_policy(policy_name)

            expect(policy_stub).to have_received(:get_policy)
              .with(anything, hash_including(deadline: expected_deadline)).twice
          end
        end

        it 'raises Unavailable without calling the service once the deadline has passed', :aggregate_failures do
          freeze_time do
            allow(policy_stub).to receive(:get_policy).and_return(response)

            client.find_policy(policy_name)
            travel(described_class::WEB_REQUEST_READ_SECONDS.seconds)

            expect { client.find_policy(policy_name) }
              .to raise_error(Govern::PolicyPlatform::Unavailable, /read time/)
            expect(policy_stub).to have_received(:get_policy).once
          end
        end
      end
    end

    context 'when the service is unavailable' do
      before do
        stub_const("#{described_class}::RETRY_BASE_INTERVAL", 0)
      end

      it 'retries and succeeds, without logging a failed call', :aggregate_failures do
        allow(Gitlab::AppJsonLogger).to receive(:info)
        attempts = 0
        allow(policy_stub).to receive(:get_policy) do
          attempts += 1
          raise GRPC::Unavailable, 'down' if attempts < described_class::BACKGROUND_READ_BUDGET.attempts

          v1::GetPolicyResponse.new(policy: policy_message)
        end

        expect(client.find_policy(policy_name).name).to eq(policy_name)
        expect(Gitlab::AppJsonLogger).not_to have_received(:info)
      end

      it 'raises Unavailable after the last attempt', :aggregate_failures do
        attempts = described_class::BACKGROUND_READ_BUDGET.attempts

        expect(&find_raising(GRPC::Unavailable.new('down')))
          .to raise_error(Govern::PolicyPlatform::Unavailable, 'policy-platform is unavailable')
        expect(policy_stub).to have_received(:get_policy).exactly(attempts).times
        expect(Govern::PolicyPlatform::Token).to have_received(:for_user).exactly(attempts).times
      end

      it 'passes the retry interval to Retriable' do
        allow(policy_stub).to receive(:get_policy).and_raise(GRPC::Unavailable, 'down')

        expect(Retriable).to receive(:retriable)
          .with(hash_including(base_interval: described_class::RETRY_BASE_INTERVAL)).and_call_original

        expect { client.find_policy(policy_name) }.to raise_error(Govern::PolicyPlatform::Unavailable)
      end

      context 'with each RPC' do
        where(:rpc, :grpc_method, :client_method, :arguments) do
          [
            [:create_policy, 'CreatePolicy', :create_policy, [{ display_name: 'Nightly freeze' }]],
            [:get_policy, 'GetPolicy', :find_policy, ['organizations/1/policies/1']],
            [:list_policies, 'ListPolicies', :list_policies, []]
          ]
        end

        with_them do
          it 'logs the failed call once with its RPC, gRPC status and duration', :aggregate_failures do
            allow(Gitlab::AppJsonLogger).to receive(:info)
            allow(policy_stub).to receive(rpc).and_raise(GRPC::Unavailable, 'down')

            expect { client.public_send(client_method, *arguments) }
              .to raise_error(Govern::PolicyPlatform::Unavailable)

            expect(Gitlab::AppJsonLogger).to have_received(:info).once.with(
              event: 'govern_policy_platform_call_failed',
              feature_category: :security_policy_management,
              'grpc.method' => grpc_method,
              'class_name' => described_class.name,
              'error_type' => 'GRPC::Unavailable',
              'duration_s' => a_kind_of(Float),
              'gl_organization_id' => organization.id
            )
          end
        end
      end

      it 'does not retry a write', :aggregate_failures do
        allow(policy_stub).to receive(:create_policy).and_raise(GRPC::Unavailable, 'down')

        expect { client.create_policy({ display_name: 'Nightly freeze' }) }
          .to raise_error(Govern::PolicyPlatform::Unavailable)
        expect(policy_stub).to have_received(:create_policy).once
      end
    end
  end

  describe 'authorization' do
    it 'sends the bearer token only in the call metadata, never to the log', :aggregate_failures do
      logged = []
      %i[debug info warn error].each do |level|
        allow(Gitlab::AppLogger).to receive(level) { |*args| logged << args }
      end

      expect(policy_stub).to receive(:get_policy) do |_request, metadata:, **|
        expect(metadata).to eq('authorization' => 'Bearer jwt-token')

        v1::GetPolicyResponse.new(policy: policy_message)
      end

      client.find_policy(policy_name)

      expect(logged).not_to be_empty
      expect(logged.to_s).not_to include('jwt-token')
    end
  end

  describe 'channel setup' do
    before do
      allow(policy_stub).to receive(:get_policy).and_return(v1::GetPolicyResponse.new(policy: policy_message))
    end

    context 'when the channel is insecure' do
      it 'uses the insecure credentials and the configured channel arguments' do
        client.find_policy(policy_name)

        expect(v1::PolicyService::Stub).to have_received(:new).with(
          address,
          :this_channel_is_insecure,
          channel_args: described_class::CHANNEL_ARGS,
          interceptors: [Labkit::Correlation::GRPC::ClientInterceptor.instance]
        )
      end

      it 'logs the insecure channel once per address' do
        2.times do
          described_class.reset_stubs!
          client.find_policy(policy_name)
        end

        expect(Gitlab::AppLogger).to have_received(:info).with(
          a_hash_including(message: 'Using an insecure policy-platform gRPC channel', address: address)
        ).once
      end
    end

    context 'when the channel is secure' do
      let(:secure) { true }
      let(:credentials) { instance_double(GRPC::Core::ChannelCredentials) }

      before do
        allow(::Gitlab::X509::Certificate).to receive(:ca_certs_bundle).and_return('cert-data')
        allow(GRPC::Core::ChannelCredentials).to receive(:new).with('cert-data').and_return(credentials)
      end

      it 'uses TLS credentials and logs nothing', :aggregate_failures do
        client.find_policy(policy_name)

        expect(v1::PolicyService::Stub).to have_received(:new).with(address, credentials, any_args)
        expect(Gitlab::AppLogger).not_to have_received(:info)
      end
    end

    it 'reuses one stub per service across clients' do
      client.find_policy(policy_name)
      described_class.new(organization: organization).find_policy(policy_name)

      expect(v1::PolicyService::Stub).to have_received(:new).once
    end

    it 'rebuilds the stub after reset_stubs!' do
      client.find_policy(policy_name)
      described_class.reset_stubs!
      client.find_policy(policy_name)

      expect(v1::PolicyService::Stub).to have_received(:new).twice
    end
  end
end
