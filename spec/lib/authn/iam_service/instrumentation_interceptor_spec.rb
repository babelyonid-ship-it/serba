# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Authn::IamService::InstrumentationInterceptor, feature_category: :system_access do
  let(:interceptor) { described_class.new }
  let(:request) { Gitlab::Iam::Auth::V1::HealthRequest.new }
  let(:call) { double('call') } # rubocop:disable RSpec/VerifiedDoubles -- No concrete class available for gRPC call
  let(:grpc_method) { '/gitlab.iam.auth.v1.AuthService/Health' }

  before do
    allow(Gitlab::Metrics::System).to receive(:monotonic_time).and_return(1.0, 1.3)
    allow(Gitlab::Instrumentation::IamService).to receive(:add_call)
  end

  describe '#request_response' do
    def request_response(&block)
      interceptor.request_response(request: request, call: call, method: grpc_method, metadata: {}, &block)
    end

    context 'when the call succeeds' do
      let(:response) { Gitlab::Iam::Auth::V1::HealthResponse.new }

      it 'returns the response and records the call', :aggregate_failures do
        expect(request_response { response }).to eq(response)
        expect(Gitlab::Instrumentation::IamService)
          .to have_received(:add_call).with(duration: be_within(0.001).of(0.3))
      end
    end

    context 'when the call fails' do
      it 'records the call and raises the error again', :aggregate_failures do
        expect { request_response { raise GRPC::DeadlineExceeded } }.to raise_error(GRPC::DeadlineExceeded)
        expect(Gitlab::Instrumentation::IamService)
          .to have_received(:add_call).with(duration: be_within(0.001).of(0.3))
      end
    end
  end
end
