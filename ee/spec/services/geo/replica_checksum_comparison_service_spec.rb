# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Geo::ReplicaChecksumComparisonService, feature_category: :geo_replication do
  let_it_be(:project) { create(:project) }

  let(:repository) { project.repository }
  let(:replicable_name) { 'project_repository' }
  let(:counter) { instance_double(Prometheus::Client::Counter, increment: nil) }

  subject(:service) { described_class.new(repository, replicable_name: replicable_name) }

  def details(storage_name, checksum)
    Gitaly::RepositoryReplicasResponse::RepositoryDetails.new(
      repository: Gitaly::Repository.new(storage_name: storage_name),
      checksum: checksum
    )
  end

  def replicas_response(primary, *replicas)
    Gitaly::RepositoryReplicasResponse.new(primary: primary, replicas: replicas)
  end

  def metadata(generation, *replicas)
    Gitaly::GetRepositoryMetadataResponse.new(
      generation: generation,
      replicas: replicas.map do |storage, replica_generation, assigned = true|
        Gitaly::GetRepositoryMetadataResponse::Replica.new(
          storage: storage, generation: replica_generation, assigned: assigned
        )
      end
    )
  end

  def stub_replicas(response = nil, error: nil, metadata_calls: nil)
    metadata_calls ||= [uniform_metadata(response)] * 2

    allow_next_instance_of(Gitlab::GitalyClient::PraefectInfoService) do |info_service|
      allow(info_service).to receive(:repository_metadata).and_return(*metadata_calls)

      if error
        allow(info_service).to receive(:replicas).and_raise(error)
      else
        allow(info_service).to receive(:replicas).and_return(response)
      end
    end
  end

  def uniform_metadata(response)
    copies = [response&.primary, *response&.replicas].compact

    metadata(1, *copies.map { |copy| [copy.repository.storage_name, 1] })
  end

  before do
    allow(Gitlab::Metrics).to receive(:counter).and_call_original
    allow(Gitlab::Metrics).to receive(:counter)
      .with(:geo_replica_checksum_comparisons_total, anything).and_return(counter)
  end

  describe '#execute' do
    shared_examples 'a counted comparison' do |result|
      it "increments the counter with result #{result}" do
        service.execute

        expect(counter).to have_received(:increment).with(replicable_name: replicable_name, result: result).once
      end
    end

    context 'when every copy has the same checksum' do
      before do
        stub_replicas(replicas_response(details('a', 'abc'), details('b', 'abc'), details('c', 'abc')))
      end

      it 'returns the agreed checksum', :aggregate_failures do
        response = service.execute

        expect(response).to be_success
        expect(response.payload).to eq(checksum: 'abc')
      end

      it_behaves_like 'a counted comparison', :agreed
    end

    context 'when there is a single copy and no replicas' do
      before do
        stub_replicas(replicas_response(details('a', 'abc')))
      end

      it 'returns the checksum' do
        expect(service.execute.payload).to eq(checksum: 'abc')
      end

      it_behaves_like 'a counted comparison', :agreed
    end

    context 'when the checksums differ' do
      before do
        stub_replicas(replicas_response(details('a', 'abc'), details('b', 'def')))
      end

      it 'returns a disagreed error', :aggregate_failures do
        response = service.execute

        expect(response).to be_error
        expect(response.reason).to eq(:disagreed)
        expect(response.message).to eq('Replica checksums disagree')
      end

      it 'logs the storage names and their checksums' do
        expect(Gitlab::Geo::Logger).to receive(:warn).with(
          hash_including(
            message: 'Replica checksums disagree',
            replicable_name: replicable_name,
            disk_path: project.repository.disk_path,
            checksums: [
              { storage_name: 'a', checksum: 'abc' },
              { storage_name: 'b', checksum: 'def' }
            ]
          )
        )

        service.execute
      end

      it_behaves_like 'a counted comparison', :disagreed
    end

    context 'when a replica checksum is blank' do
      before do
        stub_replicas(replicas_response(details('a', 'abc'), details('b', '')))
      end

      it 'returns an incomplete error' do
        expect(service.execute.reason).to eq(:incomplete)
      end

      it_behaves_like 'a counted comparison', :incomplete
    end

    context 'when the response has no copies' do
      before do
        stub_replicas(replicas_response(nil))
      end

      it 'returns an incomplete error' do
        expect(service.execute.reason).to eq(:incomplete)
      end

      it_behaves_like 'a counted comparison', :incomplete
    end

    context 'when Praefect is not in use' do
      before do
        stub_replicas(error: GRPC::Unimplemented.new)
      end

      it 'returns an unimplemented error' do
        expect(service.execute.reason).to eq(:unimplemented)
      end

      it_behaves_like 'a counted comparison', :unimplemented
    end

    context 'when the call times out' do
      before do
        stub_replicas(error: GRPC::DeadlineExceeded.new)
      end

      it 'returns a timed out error' do
        expect(service.execute.reason).to eq(:timed_out)
      end

      it_behaves_like 'a counted comparison', :timed_out
    end

    context 'when the call fails for another reason' do
      before do
        stub_replicas(error: GRPC::Internal.new)
      end

      it 'returns an incomplete error and logs it', :aggregate_failures do
        expect(Gitlab::Geo::Logger).to receive(:warn)
          .with(hash_including(message: 'Replica checksum comparison failed', replicable_name: replicable_name,
            disk_path: project.repository.disk_path))

        expect(service.execute.reason).to eq(:incomplete)
      end

      it_behaves_like 'a counted comparison', :incomplete
    end

    context 'when a replica is lagging behind' do
      let(:info_service) { instance_double(Gitlab::GitalyClient::PraefectInfoService) }
      let(:lagging_metadata) { metadata(3, ['a', 3], ['b', 3], ['c', 2]) }

      before do
        allow(Gitlab::GitalyClient::PraefectInfoService).to receive(:new).and_return(info_service)
        allow(info_service).to receive(:repository_metadata).and_return(lagging_metadata)
      end

      [['a different', 'old'], ['a blank', '']].each do |description, lagging_checksum|
        it "ignores a lagging replica with #{description} checksum", :aggregate_failures do
          allow(info_service).to receive(:replicas)
            .and_return(replicas_response(details('a', 'abc'), details('b', 'abc'), details('c', lagging_checksum)))

          response = service.execute

          expect(response).to be_success
          expect(response.payload).to eq(checksum: 'abc')
        end
      end

      it 'returns a disagreed error when the up to date replicas differ', :aggregate_failures do
        allow(info_service).to receive(:replicas)
          .and_return(replicas_response(details('a', 'abc'), details('b', 'def'), details('c', 'abc')))

        expect(Gitlab::Geo::Logger).to receive(:warn).with(
          hash_including(
            message: 'Replica checksums disagree',
            generation: 3,
            checksums: [{ storage_name: 'a', checksum: 'abc' }, { storage_name: 'b', checksum: 'def' }]
          )
        )

        expect(service.execute.reason).to eq(:disagreed)
      end

      it 'returns incomplete when fewer than two copies are returned up to date', :aggregate_failures do
        allow(info_service).to receive(:replicas)
          .and_return(replicas_response(details('a', 'abc'), details('c', 'old')))

        response = service.execute

        expect(response.reason).to eq(:incomplete)
        expect(response.message).to eq('Fewer than two replicas are up to date')
      end

      it 'logs the generation and the up to date storages when fewer than two copies are returned up to date' do
        allow(info_service).to receive(:replicas)
          .and_return(replicas_response(details('a', 'abc'), details('c', 'old')))

        expect(Gitlab::Geo::Logger).to receive(:info).with(
          a_hash_including(
            message: 'Fewer than two replicas are up to date',
            replicable_name: replicable_name,
            disk_path: project.repository.disk_path,
            generation: 3,
            up_to_date_storages: %w[a b]
          )
        )

        service.execute
      end
    end

    context 'when fewer than two assigned replicas are up to date' do
      let(:info_service) { instance_double(Gitlab::GitalyClient::PraefectInfoService) }

      before do
        allow(Gitlab::GitalyClient::PraefectInfoService).to receive(:new).and_return(info_service)
        allow(info_service).to receive(:repository_metadata).and_return(metadata(3, ['a', 3], ['b', 2]))
      end

      it 'returns an incomplete error without requesting checksums', :aggregate_failures do
        expect(info_service).not_to receive(:replicas)

        response = service.execute

        expect(response.reason).to eq(:incomplete)
        expect(response.message).to eq('Fewer than two replicas are up to date')
      end

      it 'logs the generation and the up to date storages' do
        expect(Gitlab::Geo::Logger).to receive(:info).with(
          a_hash_including(
            message: 'Fewer than two replicas are up to date',
            replicable_name: replicable_name,
            disk_path: project.repository.disk_path,
            generation: 3,
            up_to_date_storages: ['a']
          )
        )

        service.execute
      end

      it_behaves_like 'a counted comparison', :incomplete
    end

    context 'when an unassigned replica is at the latest generation' do
      let(:info_service) { instance_double(Gitlab::GitalyClient::PraefectInfoService) }

      before do
        allow(Gitlab::GitalyClient::PraefectInfoService).to receive(:new).and_return(info_service)
        allow(info_service).to receive(:repository_metadata)
          .and_return(metadata(5, ['a', 5], ['b', 4], ['c', 5, false]))
      end

      it 'does not count it as up to date', :aggregate_failures do
        expect(info_service).not_to receive(:replicas)

        expect(service.execute.reason).to eq(:incomplete)
      end

      it_behaves_like 'a counted comparison', :incomplete
    end

    context 'when only one replica is assigned' do
      before do
        stub_replicas(replicas_response(details('a', 'abc')), metadata_calls: [metadata(3, ['a', 3])] * 2)
      end

      it 'returns its checksum' do
        expect(service.execute.payload).to eq(checksum: 'abc')
      end
    end

    context 'when the generation changes during the comparison' do
      before do
        stub_replicas(replicas_response(details('a', 'abc'), details('b', 'def')),
          metadata_calls: [metadata(3, ['a', 3], ['b', 3]), metadata(4, ['a', 4], ['b', 3])])
      end

      it 'returns an incomplete error', :aggregate_failures do
        response = service.execute

        expect(response.reason).to eq(:incomplete)
        expect(response.message).to eq('Replica generation changed during the comparison')
      end

      it 'logs both generations' do
        expect(Gitlab::Geo::Logger).to receive(:info).with(
          a_hash_including(
            message: 'Replica generation changed during the comparison',
            replicable_name: replicable_name,
            disk_path: project.repository.disk_path,
            generation: 3,
            generation_after: 4
          )
        )

        service.execute
      end

      it_behaves_like 'a counted comparison', :incomplete
    end

    context 'when the metadata call fails' do
      let(:info_service) { instance_double(Gitlab::GitalyClient::PraefectInfoService) }

      before do
        allow(Gitlab::GitalyClient::PraefectInfoService).to receive(:new).and_return(info_service)
      end

      {
        GRPC::Unimplemented => :unimplemented,
        GRPC::DeadlineExceeded => :timed_out,
        GRPC::NotFound => :incomplete
      }.each do |error_class, reason|
        it "returns #{reason} for #{error_class} without requesting checksums", :aggregate_failures do
          allow(info_service).to receive(:repository_metadata).and_raise(error_class.new)
          expect(info_service).not_to receive(:replicas)

          expect(service.execute.reason).to eq(reason)
          expect(counter).to have_received(:increment).with(replicable_name: replicable_name, result: reason)
        end
      end

      it 'returns the failure of the second metadata call', :aggregate_failures do
        allow(info_service).to receive_messages(replicas: replicas_response(details('a', 'abc'), details('b', 'abc')))
        allow(info_service).to receive(:repository_metadata)
          .and_invoke(-> { metadata(3, ['a', 3], ['b', 3]) }, -> { raise GRPC::DeadlineExceeded })

        expect(service.execute.reason).to eq(:timed_out)
      end
    end
  end
end
