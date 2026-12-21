# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Resolvers::LastCommitResolver, feature_category: :source_code_management do
  include GraphqlHelpers
  include RepoHelpers

  let(:project) { create(:project, :repository) }
  let(:repository) { project.repository }
  let(:path) { '/' }

  describe '#resolve' do
    context 'with the repository read rate limit' do
      let(:ref) { 'master' }

      subject(:resolve_commit) do
        resolve(described_class, obj: repository, args: { path: path, ref: ref, ref_type: 'heads' })
      end

      before do
        repository
      end

      around do |example|
        Gitlab::IpAddressState.with('198.51.100.1') { example.run }
      end

      it 'rejects a throttled request before any Gitaly call', :aggregate_failures do
        allow(Gitlab::ApplicationRateLimiter).to receive(:throttled?)
          .with(:repository_read_unauthenticated, scope: { ip: '198.51.100.1' })
          .and_return(true)
        expect(Gitlab::GitalyClient).not_to receive(:call)

        expect_graphql_error_to_be_created(Gitlab::Graphql::Errors::ResourceNotAvailable) { resolve_commit }
      end

      it 'resolves when not throttled' do
        allow(Gitlab::ApplicationRateLimiter).to receive(:throttled?).and_return(false)

        expect(resolve_commit).to eq(repository.commits(ref, limit: 1).last)
      end
    end

    context 'with new GraphQL query' do
      let(:ref_type) { 'heads' }
      let(:commit) { resolve(described_class, obj: repository, args: { path: path, ref: ref, ref_type: ref_type }) }

      context 'when last commit is a merge commit' do
        let(:ref) { 'master' }

        it 'resolves to the merge commit' do
          expect(commit).to eq(repository.commits(ref, limit: 1).last)
        end
      end

      context 'when last commit is for a different branch and path' do
        let(:ref) { 'fix' }
        let(:path) { 'files' }

        it 'resolves commit' do
          expect(commit).to eq(repository.commits(ref, path: path, limit: 1).last)
        end
      end

      context 'when last commit is for a wildcard pathspec' do
        let(:ref) { 'fix' }
        let(:path) { 'files/*' }

        it 'returns nil' do
          expect(commit).to be_nil
        end
      end

      context 'when last commit has pathspec characters' do
        let(:ref) { 'fix' }
        let(:path) { ':wq' }

        before do
          create_file_in_repo(project, ref, ref, path, 'Test file')
        end

        it 'resolves commit' do
          expect(commit).to eq(repository.commits(ref, path: path, limit: 1).last)
        end
      end

      context 'when last commit does not exist' do
        let(:ref) { 'master' }
        let(:path) { 'does-not-exist' }

        it 'returns nil' do
          expect(commit).to be_nil
        end
      end

      context 'when the repository does not exist' do
        let(:project) { create(:project) }
        let(:ref) { 'master' }

        it 'returns nil instead of raising' do
          expect(commit).to be_nil
        end
      end

      context 'when the ref is ambiguous' do
        let(:ref) { 'v1.0.0' }
        let(:ref_type) { 'tags' }

        before do
          project.repository.create_branch(ref)
        end

        context 'when last commit is for a tag' do
          it 'resolves commit' do
            expect(commit.id).to eq(repository.find_tag(ref).dereferenced_target.id)
          end
        end

        context 'when last commit is for a branch' do
          let(:ref_type) { 'heads' }

          it 'resolves commit' do
            expect(commit.id).to eq(repository.find_branch(ref).target)
          end
        end
      end
    end

    context 'with old GraphQL query' do
      let(:tree) { repository.tree(ref, path) }
      let(:commit) { resolve(described_class, obj: tree) }

      context 'when last commit is a merge commit' do
        let(:ref) { 'master' }
        let(:path) { '/' }

        it 'resolves to the merge commit' do
          expect(commit).to eq(repository.commits(ref, limit: 1).last)
        end
      end

      context 'when last commit is for a different branch and path' do
        let(:ref) { 'fix' }
        let(:path) { 'files' }

        it 'resolves commit' do
          expect(commit).to eq(repository.commits(ref, path: path, limit: 1).last)
        end
      end

      context 'when last commit is for a wildcard pathspec' do
        let(:ref) { 'fix' }
        let(:path) { 'files/*' }

        it 'returns nil' do
          expect(commit).to be_nil
        end
      end

      context 'when last commit has pathspec characters' do
        let(:ref) { 'fix' }
        let(:path) { ':wq' }

        before do
          create_file_in_repo(project, ref, ref, path, 'Test file')
        end

        it 'resolves commit' do
          expect(commit).to eq(repository.commits(ref, path: path, limit: 1).last)
        end
      end

      context 'when last commit does not exist' do
        let(:ref) { 'master' }
        let(:path) { 'does-not-exist' }

        it 'returns nil' do
          expect(commit).to be_nil
        end
      end

      context 'when the ref is ambiguous' do
        let(:ambiguous_ref) { 'v1.0.0' }

        before do
          project.repository.create_branch(ambiguous_ref)
        end

        context 'when tree is for a tag' do
          let(:tree) { repository.tree(ambiguous_ref, ref_type: 'tags') }

          it 'resolves commit' do
            expect(commit.id).to eq(repository.find_tag(ambiguous_ref).dereferenced_target.id)
          end
        end

        context 'when tree is for a branch' do
          let(:tree) { repository.tree(ambiguous_ref, ref_type: 'heads') }

          it 'resolves commit' do
            expect(commit.id).to eq(repository.find_branch(ambiguous_ref).target)
          end
        end
      end
    end
  end
end
