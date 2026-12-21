# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Projects::AfterImportWorker, feature_category: :importers do
  let(:worker) { described_class.new }
  let_it_be(:project) { create(:project, :small_repo) }
  let(:repository) { project.repository }
  let(:sha) { project.commit.sha }
  let(:housekeeping_service) { instance_double(::Repositories::HousekeepingService) }

  let(:staged_tag) { "#{::Repository::MIRROR_TAG_REF_PREFIX}v1.0.0" }
  let(:staged_branch) { "refs/remotes/#{::Repository::MIRROR_REMOTE}/main" }

  before do
    allow(::Repositories::HousekeepingService)
      .to receive(:new).with(project).and_return(housekeeping_service)

    allow(housekeeping_service).to receive(:execute).and_yield
    allow(housekeeping_service).to receive(:increment!)

    repository.write_ref(staged_tag, sha)
    repository.write_ref(staged_branch, sha)

    worker.perform(project.id)
  end

  describe '#perform' do
    it 'keeps a mirror\'s staged upstream tags' do
      expect(repository.list_refs([staged_tag]).length).to be(1)
    end

    it 'removes other refs under refs/remotes/' do
      expect(repository.list_refs([staged_branch])).to be_empty
    end
  end
end
