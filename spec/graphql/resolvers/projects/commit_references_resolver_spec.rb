# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Resolvers::Projects::CommitReferencesResolver, feature_category: :source_code_management do
  include GraphqlHelpers

  let_it_be(:user) { create(:user) }
  let_it_be(:project) { create(:project, :repository) }
  let_it_be(:commit) { project.commit }

  before_all do
    project.add_developer(user)
  end

  subject(:resolve_references) do
    resolve(described_class, obj: project, args: { commit_sha: commit.sha }, ctx: { current_user: user })
  end

  describe '#resolve' do
    it 'resolves the commit references' do
      expect(resolve_references).to be_present
    end

    context 'when the user can read the project but not its code' do
      let_it_be(:public_project) { create(:project, :public, :repository_private) }
      let_it_be(:non_member) { create(:user) }

      where(:signed_in) { [true, false] }

      with_them do
        let(:current_user) { signed_in ? non_member : nil }

        subject(:resolve_references) do
          resolve(
            described_class,
            obj: public_project,
            args: { commit_sha: commit.sha },
            ctx: { current_user: current_user }
          )
        end

        it 'raises before checking the rate limit', :aggregate_failures do
          expect(Gitlab::ApplicationRateLimiter).not_to receive(:throttled?)
          expect(Gitlab::ApplicationRateLimiter).not_to receive(:throttled_request?)

          expect_graphql_error_to_be_created(Gitlab::Graphql::Errors::ResourceNotAvailable) { resolve_references }
        end
      end
    end

    context 'with the repository read rate limit' do
      it 'rejects a throttled request before any Gitaly call', :aggregate_failures do
        allow(Gitlab::ApplicationRateLimiter).to receive(:throttled?)
          .with(:repository_read, scope: { user: user })
          .and_return(true)
        expect(Gitlab::GitalyClient).not_to receive(:call)

        expect_graphql_error_to_be_created(Gitlab::Graphql::Errors::ResourceNotAvailable) { resolve_references }
      end

      it 'resolves when not throttled' do
        allow(Gitlab::ApplicationRateLimiter).to receive(:throttled?).and_return(false)

        expect(resolve_references).to be_present
      end
    end
  end
end
