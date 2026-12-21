# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Repositories::ChangelogCommitsFinder, feature_category: :source_code_management do
  let_it_be(:project) { create(:project, :repository) }

  shared_examples 'paging changelog commits' do
    it 'only yields commits with the given trailer' do
      finder = described_class.new(
        project: project,
        from: '570e7b2abdd848b95f2f578043fc23bd6f6fd24d',
        to: 'c7fbe50c7c7419d9701eebe64b1fdacc3df5b9dd'
      )

      commits = finder.each_page('Signed-off-by').to_a.flatten

      expect(commits.length).to eq(1)
      expect(commits.first.id).to eq('5937ac0a7beb003549fc5fd26fc247adbce4a52e')
      expect(commits.first.trailers).to eq(
        'Signed-off-by' => 'Dmitriy Zaporozhets <dmitriy.zaporozhets@gmail.com>'
      )
    end

    it 'ignores commits that are reverted' do
      # This range of commits is found on the branch
      # https://gitlab.com/gitlab-org/gitlab-test/-/commits/trailers.
      finder = described_class.new(
        project: project,
        from: 'ddd0f15ae83993f5cb66a927a28673882e99100b',
        to: '694e6c2f08cad00d183682d9dede99615998a630'
      )

      commits = finder.each_page('Changelog').to_a.flatten

      expect(commits).to be_empty
    end

    it 'includes revert commits if they have a trailer' do
      finder = described_class.new(
        project: project,
        from: 'ddd0f15ae83993f5cb66a927a28673882e99100b',
        to: 'f0a5ed60d24c98ec6d00ac010c1f3f01ee0a8373'
      )

      initial_commit = project.commit('ed2e92bf50b3da2c7cbbab053f4977a4ecbd109a')
      revert_commit = project.commit('f0a5ed60d24c98ec6d00ac010c1f3f01ee0a8373')

      commits = finder.each_page('Changelog').to_a.flatten

      expect(commits).to eq([revert_commit, initial_commit])
    end

    it 'supports paginating of commits' do
      finder = described_class.new(
        project: project,
        from: 'c1acaa58bbcbc3eafe538cb8274ba387047b69f8',
        to: '5937ac0a7beb003549fc5fd26fc247adbce4a52e',
        per_page: 1
      )

      commits = finder.each_page('Signed-off-by')

      expect(commits.count).to eq(4)
    end

    context 'with reverted commits', :aggregate_failures do
      where(:object_format) do
        [Repository::FORMAT_SHA1, Repository::FORMAT_SHA256]
      end

      with_them do
        let(:project) { create(:project, :empty_repo, object_format: object_format) }
        let(:repository) { project.repository }

        def create_commit(path, message)
          repository.create_file(project.creator, path, 'content', message: message, branch_name: 'master')
        end

        it 'ignores commits that are reverted' do
          base = create_commit('base.txt', 'Base')
          kept = create_commit('kept.txt', "Add kept feature\n\nChangelog: added")
          reverted = create_commit('feature.txt', "Add feature\n\nChangelog: added")
          revert = create_commit('revert.txt', "Revert \"Add feature\"\n\nThis reverts commit #{reverted}.")

          expect(reverted.length).to eq(object_format == Repository::FORMAT_SHA256 ? 64 : 40)

          finder = described_class.new(project: project, from: base, to: revert)

          expect(finder.each_page('Changelog').to_a.flatten.map(&:id)).to eq([kept])
        end
      end
    end

    context 'with trailer keys that need exact matching' do
      let(:finder) { described_class.new(project: trailers_project, from: trailers_base, to: 'master') }

      where(:trailer, :titles) do
        [
          ['Changelog', %w[Spaced Plain]],
          ['changelog', %w[Lowercase]],
          ['Weird[key]*', %w[Raw]],
          ['Fix\.by', %w[Escaped]]
        ]
      end

      with_them do
        it 'only yields commits with exactly that trailer key' do
          expect(pages.flatten.map(&:title)).to eq(titles)
        end
      end
    end
  end

  describe '#each_page' do
    subject(:pages) { finder.each_page(trailer).to_a }

    let_it_be(:trailers_project) { create(:project, :empty_repo) }
    let_it_be(:trailers_base) do
      signed_off = 'Signed-off-by: Alice <alice@example.com>'
      messages = [
        'Base',
        "Plain\n\nChangelog: added",
        "Spaced\n\nChangelog : added",
        "Lowercase\n\nchangelog: added",
        "Raw\n\n#{signed_off}\nWeird[key]*: value",
        "Escaped\n\n#{signed_off}\nFix\\.by: value",
        "Body\n\nChangelog: mentioned in the body\n\nMore text.\n\n#{signed_off}",
        "Tabbed\n\n#{signed_off}\nTab\tkey: value",
        "Reverted\n\nChangelog: added\n#{signed_off}\nTab\tkey: value"
      ]

      shas = messages.each_with_index.map do |message, index|
        trailers_project.repository.create_file(
          trailers_project.creator, "#{index}.txt", 'content', message: message, branch_name: 'master'
        )
      end

      trailers_project.repository.create_file(
        trailers_project.creator, 'revert.txt', 'content',
        message: "Revert\n\nTHIS REVERTS COMMIT #{shas.last}.", branch_name: 'master'
      )

      shas.first
    end

    it_behaves_like 'paging changelog commits'

    context 'with a commit range' do
      let(:finder) do
        described_class.new(
          project: project,
          from: '570e7b2abdd848b95f2f578043fc23bd6f6fd24d',
          to: 'c7fbe50c7c7419d9701eebe64b1fdacc3df5b9dd'
        )
      end

      let(:trailer) { 'Signed-off-by' }

      it 'asks Gitaly only for commits that mention the trailer or a revert', :aggregate_failures do
        expect(project.repository).to receive(:list_commits).with(
          ref: '570e7b2abdd848b95f2f578043fc23bd6f6fd24d..c7fbe50c7c7419d9701eebe64b1fdacc3df5b9dd',
          query: ['^Signed-off-by[[:space:]]*:', '^This reverts commit '],
          trailers: true,
          pagination_params: { page_token: nil, limit: described_class::COMMITS_PER_PAGE }
        ).and_call_original
        expect(project.repository).not_to receive(:commits)

        expect(pages.flatten.length).to eq(1)
      end

      context 'when no commit messages match the trailer' do
        let(:trailer) { 'Nonexistent-Trailer' }

        it 'does not yield any pages' do
          expect(pages).to be_empty
        end
      end
    end

    context 'with one commit per page' do
      let(:finder) do
        described_class.new(
          project: project,
          from: 'c1acaa58bbcbc3eafe538cb8274ba387047b69f8',
          to: '5937ac0a7beb003549fc5fd26fc247adbce4a52e',
          per_page: 1
        )
      end

      let(:trailer) { 'Signed-off-by' }

      it 'does not request a page after the last one', :aggregate_failures do
        expect(project.repository).to receive(:list_commits).exactly(4).times.and_call_original

        expect(pages.size).to eq(4)
      end
    end

    context 'when the trailer contains a line break' do
      let(:finder) { described_class.new(project: trailers_project, from: trailers_base, to: 'master') }
      let(:trailer) { "Change\nlog" }

      it 'fetches all commits without a message filter', :aggregate_failures do
        expect(trailers_project.repository).not_to receive(:list_commits)
        expect(trailers_project.repository).to receive(:commits).at_least(:once).and_call_original

        expect(pages.flatten).to be_empty
      end
    end

    context 'when the trailer contains a tab' do
      let(:finder) do
        described_class.new(project: trailers_project, from: trailers_base, to: 'master', per_page: 1)
      end

      let(:trailer) { "Tab\tkey" }

      it 'pages through all commits and skips reverted ones', :aggregate_failures do
        expect(trailers_project.repository).not_to receive(:list_commits)

        expect(pages.size).to eq(9)
        expect(pages.flatten.map(&:title)).to eq(%w[Tabbed])
      end
    end
  end

  describe '#revert_commit_sha' do
    let(:finder) { described_class.new(project: project, from: 'a', to: 'b') }

    it 'returns the SHA of a reverted commit' do
      commit = instance_double(
        Commit,
        description: 'This reverts commit 152c03af1b09f50fa4b567501032b106a3a81ff3.'
      )

      expect(finder.send(:revert_commit_sha, commit))
        .to eq('152c03af1b09f50fa4b567501032b106a3a81ff3')
    end

    it 'returns the SHA-256 of a reverted commit' do
      sha = '6d5a0e5bb0a1e7c8ab7e1a3a3e5e3f0de6b4f3e1c2b7a9d8e4f5c6b7a8d9e0f1'
      commit = instance_double(Commit, description: "This reverts commit #{sha}.")

      expect(finder.send(:revert_commit_sha, commit)).to eq(sha)
    end

    it 'does not capture hex text that follows a SHA-1 after a space' do
      commit = instance_double(
        Commit,
        description: 'This reverts commit 152c03af1b09f50fa4b567501032b106a3a81ff3 0123456789abcdef01234567'
      )

      expect(finder.send(:revert_commit_sha, commit))
        .to eq('152c03af1b09f50fa4b567501032b106a3a81ff3')
    end

    it 'returns nil when the commit is not a revert commit' do
      commit = instance_double(Commit, description: 'foo')

      expect(finder.send(:revert_commit_sha, commit)).to be_nil
    end

    it 'returns nil when the commit has no description' do
      commit = instance_double(Commit, description: nil)

      expect(finder.send(:revert_commit_sha, commit)).to be_nil
    end
  end
end
