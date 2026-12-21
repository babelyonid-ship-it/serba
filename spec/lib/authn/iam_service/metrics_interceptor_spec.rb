# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Authn::IamService::MetricsInterceptor, feature_category: :system_access do
  using RSpec::Parameterized::TableSyntax

  subject(:interceptor) { described_class.new }

  let(:histogram) { instance_double(Prometheus::Client::Histogram, observe: nil) }
  let(:counter) { instance_double(Prometheus::Client::Counter, increment: nil) }
  let(:method) { '/gitlab.iam.auth.v1.ConsentService/Get' }
  let(:labels) { { grpc_service: 'gitlab.iam.auth.v1.ConsentService', grpc_method: 'Get', grpc_code: grpc_code } }
  let(:grpc_code) { 'OK' }

  before do
    allow(Gitlab::Metrics).to receive_messages(histogram: histogram, counter: counter)
    allow(Gitlab::Metrics::System).to receive(:monotonic_time).and_return(1.0, 1.25)
  end

  def intercept(&block)
    interceptor.request_response(request: :request, call: :call, method: method, metadata: {}, &block)
  end

  describe 'DURATION_BUCKETS' do
    it 'has a top bucket above the longest IAM client timeout' do
      expect(described_class::DURATION_BUCKETS.last).to be > Authn::IamService::DataAccessClient::TIMEOUT_SECONDS
    end
  end

  describe '#request_response' do
    it 'returns the response and records the duration and an OK status', :aggregate_failures do
      expect(intercept { :response }).to eq(:response)

      expect(histogram).to have_received(:observe).with(labels, 0.25)
      expect(counter).to have_received(:increment).with(labels)
    end

    it 'fetches the metrics once per interceptor', :aggregate_failures do
      2.times { intercept { :response } }

      expect(Gitlab::Metrics).to have_received(:histogram).once
      expect(Gitlab::Metrics).to have_received(:counter).once
    end

    it 'defines the metrics' do
      intercept { :response }

      expect(Gitlab::Metrics).to have_received(:histogram)
        .with(:iam_grpc_client_handling_seconds, anything, {}, described_class::DURATION_BUCKETS)
      expect(Gitlab::Metrics).to have_received(:counter).with(:iam_grpc_client_handled_total, anything, {})
    end

    context 'when the call raises' do
      where(:error, :grpc_code) do
        GRPC::DeadlineExceeded.new | 'DeadlineExceeded'
        GRPC::Unavailable.new      | 'Unavailable'
        GRPC::NotFound.new         | 'NotFound'
        GRPC::Cancelled.new        | 'Canceled'
        Errno::ECONNREFUSED.new    | 'Unknown'
        Interrupt.new              | 'Unknown'
      end

      with_them do
        it 're-raises the error and records its status', :aggregate_failures do
          expect { intercept { raise error } }.to raise_error(error.class)

          expect(histogram).to have_received(:observe).with(labels, 0.25)
          expect(counter).to have_received(:increment).with(labels)
        end
      end
    end

    context 'when the method is malformed' do
      let(:method) { 'bad' }

      it 'records unknown for the service and method' do
        intercept { :response }

        expect(counter).to have_received(:increment)
          .with({ grpc_service: 'unknown', grpc_method: 'unknown', grpc_code: 'OK' })
      end
    end

    context 'when recording fails' do
      before do
        allow(histogram).to receive(:observe).and_raise(StandardError, 'registry unavailable')
        allow(Gitlab::ErrorTracking).to receive(:track_exception)
      end

      it 'returns the response and tracks the error', :aggregate_failures do
        expect(intercept { :response }).to eq(:response)

        expect(Gitlab::ErrorTracking).to have_received(:track_exception)
          .with(an_instance_of(StandardError), grpc_method: method)
      end
    end
  end
end
