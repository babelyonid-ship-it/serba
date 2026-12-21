# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DetectRepositoryLanguagesWorker, feature_category: :source_code_management do
  let_it_be(:project) { create(:project) }

  subject(:worker) { described_class.new }

  describe '#perform' do
    it 'calls de DetectRepositoryLanguages service' do
      service = double
      allow(::Projects::DetectRepositoryLanguagesService).to receive(:new).and_return(service)
      expect(service).to receive(:execute)

      worker.perform(project.id)
    end

    context 'when invalid ids are used' do
      it 'does not raise when the project could not be found' do
        expect do
          worker.perform(-1)
        end.not_to raise_error
      end
    end

    context 'when the service raises an error' do
      it 'tracks the exception without raising' do
        allow_next_instance_of(::Projects::DetectRepositoryLanguagesService) do |service|
          allow(service).to receive(:execute).and_raise(Gitlab::Git::CommandError, 'linguist language_id not found')
        end

        expect(Gitlab::ErrorTracking).to receive(:track_exception).with(
          an_instance_of(Gitlab::Git::CommandError),
          project_id: project.id
        )

        expect { worker.perform(project.id) }.not_to raise_error
      end
    end

    context 'when Gitaly rejects the default branch as an invalid revision' do
      let_it_be(:project_with_repository) { create(:project, :small_repo) }

      it 'tracks the exception without raising', :aggregate_failures do
        allow_next_instance_of(Gitlab::GitalyClient::CommitService) do |service|
          allow(service).to receive(:languages)
            .and_raise(GRPC::InvalidArgument, "revision can't start with '-'")
        end

        expect(Gitlab::ErrorTracking).to receive(:track_exception).with(
          an_instance_of(ArgumentError).and(having_attributes(message: /revision can't start with '-'/)),
          project_id: project_with_repository.id
        )

        expect { worker.perform(project_with_repository.id) }.not_to raise_error
      end
    end
  end
end
