# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::GitalyClient::CleanupService, feature_category: :gitaly do
  using RSpec::Parameterized::TableSyntax

  let(:project) { create(:project) }
  let(:client) { described_class.new(project.repository) }

  describe '#apply_bfg_object_map_stream' do
    before do
      ::Gitlab::GitalyClient.clear_stubs!
    end

    it 'sends an apply_bfg_object_map_stream message' do
      expect_next_instance_of(Gitaly::CleanupService::Stub) do |instance|
        expect(instance).to receive(:apply_bfg_object_map_stream)
          .with(kind_of(Enumerator), kind_of(Hash))
          .and_return(instance_double(GRPC::ActiveCall::Operation, execute: [], trailing_metadata: {}))
      end

      client.apply_bfg_object_map_stream(StringIO.new)
    end

    it 'asks to cancel the call when the consumer stops reading' do
      client

      expect(Gitlab::GitalyClient).to receive(:call)
        .with(
          anything, :cleanup_service, :apply_bfg_object_map_stream, anything,
          hash_including(cancel_abandoned_stream: true)
        )
        .and_return([])

      client.apply_bfg_object_map_stream(StringIO.new)
    end

    describe 'streamed requests' do
      let(:streamed_requests) do
        client # create the project before GitalyClient.call is stubbed
        enum = nil
        allow(Gitlab::GitalyClient).to receive(:call) do |*args|
          enum = args[3]
          []
        end

        client.apply_bfg_object_map_stream(io)
        enum.to_a
      end

      before do
        stub_const('Gitlab::GitalyClient::RepositoryService::MAX_MSG_SIZE', 4)
      end

      where(:object_map, :expected_chunks) do
        ''           | []
        'abcdefgh'   | %w[abcd efgh]
        'abcdefghij' | %w[abcd efgh ij]
      end

      with_them do
        let(:io) { StringIO.new(object_map) }

        it 'sends the repository request followed by one request per chunk' do
          expect(streamed_requests.map(&:object_map)).to eq(['', *expected_chunks])
        end
      end
    end
  end

  describe '#rewrite_history' do
    let(:blobs) { ['53855584db773c3df5b5f61f72974cb298822fbb'] }
    let(:redactions) { %w[hello world] }

    before do
      ::Gitlab::GitalyClient.clear_stubs!
    end

    subject(:rewrite_history) { client.rewrite_history(blobs: blobs, redactions: redactions) }

    it 'sends a rewrite_history message' do
      expect_next_instance_of(Gitaly::CleanupService::Stub) do |instance|
        expect(instance).to receive(:rewrite_history)
          .with(array_including(
            gitaly_request_with_params(blobs: blobs),
            gitaly_request_with_params(redactions: redactions)
          ), kind_of(Hash))
          .and_return(instance_double(GRPC::ActiveCall::Operation,
            execute: Gitaly::RewriteHistoryResponse.new, trailing_metadata: {}))
      end

      rewrite_history
    end

    context 'with a generic BadStatus error' do
      let(:generic_error) do
        GRPC::BadStatus.new(
          GRPC::Core::StatusCodes::FAILED_PRECONDITION,
          "error message"
        )
      end

      it 'raises the BadStatus error' do
        expect_next_instance_of(Gitaly::CleanupService::Stub) do |instance|
          expect(instance).to receive(:rewrite_history)
            .with(array_including(
              gitaly_request_with_params(blobs: blobs),
              gitaly_request_with_params(redactions: redactions)
            ), kind_of(Hash))
            .and_raise(generic_error)
        end

        expect { rewrite_history }.to raise_error(GRPC::BadStatus)
      end
    end

    context 'with an empty request' do
      let(:blobs) { [] }
      let(:redactions) { [] }
      let(:empty_error) do
        GRPC::InvalidArgument.new('no object IDs or text replacements specified')
      end

      it 'raises an InvalidArgument error' do
        expect_next_instance_of(Gitaly::CleanupService::Stub) do |instance|
          expect(instance).to receive(:rewrite_history)
            .with(array_including(
              gitaly_request_with_params(blobs: blobs),
              gitaly_request_with_params(redactions: redactions)
            ), kind_of(Hash))
            .and_raise(empty_error)
        end

        expect { rewrite_history }.to raise_error(ArgumentError, '3:no object IDs or text replacements specified')
      end
    end
  end
end
