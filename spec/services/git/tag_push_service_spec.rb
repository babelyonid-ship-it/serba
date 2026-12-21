# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Git::TagPushService, feature_category: :source_code_management do
  include RepoHelpers

  let(:user) { create(:user) }
  let(:project) { create(:project, :repository) }
  let(:service) { described_class.new(project, user, change: { oldrev: oldrev, newrev: newrev, ref: ref }) }

  let(:blankrev) { Gitlab::Git::SHA1_BLANK_SHA }
  let(:oldrev) { blankrev }
  let(:newrev) { "8a2a6eb295bb170b34c24c76c49ed0e9b2eaf34b" } # gitlab-test: git rev-parse refs/tags/v1.1.0
  let(:tag)   { 'v1.1.0' }
  let(:ref) { "refs/tags/#{tag}" }

  describe "Push tags" do
    subject(:execute_service) do
      service.execute
      service
    end

    it 'flushes general cached data' do
      expect(project.repository).to receive(:before_push_tag)

      execute_service
    end

    it 'does not flush the tags cache' do
      expect(project.repository).not_to receive(:expire_tags_cache)

      execute_service
    end
  end

  describe 'Hooks' do
    context 'when run on a tag' do
      it 'delegates to Git::TagHooksService' do
        expect_next_instance_of(::Git::TagHooksService) do |hooks_service|
          expect(hooks_service.project).to eq(service.project)
          expect(hooks_service.current_user).to eq(service.current_user)
          expect(hooks_service.params).to eq(service.params)

          expect(hooks_service).to receive(:execute)
        end

        service.execute
      end
    end

    context 'when run on a branch' do
      let(:ref) { 'refs/heads/master' }

      it 'does nothing' do
        expect(::Git::BranchHooksService).not_to receive(:new)

        service.execute
      end
    end
  end

  describe 'releases' do
    context 'when creating a tag' do
      let(:oldrev) { blankrev }

      it 'does nothing' do
        expect(Releases::DestroyService).not_to receive(:new)

        service.execute
      end
    end

    context 'when updating a tag' do
      let(:oldrev) { sample_commit.id }

      it 'does nothing' do
        expect(Releases::DestroyService).not_to receive(:new)

        service.execute
      end
    end

    context 'when deleting a tag' do
      let(:newrev) { blankrev }

      it 'removes associated releases' do
        expect_next_instance_of(Releases::DestroyService, project, user, tag: tag) do |instance|
          expect(instance).to receive(:execute)
        end

        service.execute
      end

      context 'when the removed tag has a release' do
        let(:tag) { 'v9.9.9' }
        let(:find_tag_calls) { [] }

        before do
          project.add_maintainer(user)
          release

          allow(Gitlab::GitalyClient).to receive(:call).and_wrap_original do |method, *args, **kwargs, &block|
            find_tag_calls << args[2] if args[2] == :find_tag
            method.call(*args, **kwargs, &block)
          end
        end

        context 'with a stored sha' do
          let(:release) { create(:release, project: project, tag: tag) }

          it 'destroys the release without looking up the removed tag', :aggregate_failures do
            expect { service.execute }.to change { project.releases.count }.by(-1)
            expect(find_tag_calls.size).to eq(0)
          end
        end

        context 'without a stored sha' do
          let(:release) { create(:release, :legacy, project: project, tag: tag) }

          it 'destroys the release and looks up the removed tag at most once', :aggregate_failures do
            expect { service.execute }.to change { project.releases.count }.by(-1)
            expect(find_tag_calls.size).to be <= 1
          end
        end
      end
    end
  end

  describe 'artifacts' do
    context 'when creating a tag' do
      let(:oldrev) { blankrev }

      it 'does nothing' do
        expect(::Ci::RefDeleteUnlockArtifactsWorker).not_to receive(:perform_async)

        service.execute
      end
    end

    context 'when updating a tag' do
      let(:oldrev) { sample_commit.id }

      it 'does nothing' do
        expect(::Ci::RefDeleteUnlockArtifactsWorker).not_to receive(:perform_async)

        service.execute
      end
    end

    context 'when deleting a tag' do
      let(:newrev) { blankrev }

      it 'unlocks artifacts' do
        expect(::Ci::RefDeleteUnlockArtifactsWorker)
          .to receive(:perform_async).with(project.id, user.id, "refs/tags/#{tag}")

        service.execute
      end
    end
  end
end
