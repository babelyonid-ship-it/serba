# frozen_string_literal: true

require 'spec_helper'

RSpec.describe BranchesFinder, feature_category: :source_code_management do
  let_it_be(:user) { create(:user) }
  let_it_be(:project) { create(:project, :repository) }

  let(:repository) { project.repository }

  let(:branch_finder) { described_class.new(repository, params) }
  let(:params) { {} }

  describe '#per_page' do
    let(:params) { { per_page: 150 } }

    it 'caps at the maximum page size' do
      expect(branch_finder.per_page).to eq(Kaminari.config.max_per_page)
    end

    context 'when per_page is blank' do
      let(:params) { { per_page: '' } }

      it 'returns nil' do
        expect(branch_finder.per_page).to be_nil
      end
    end
  end

  describe '#execute' do
    subject(:found_branches) { branch_finder.execute }

    context 'when sorting only' do
      context 'when sorting by name' do
        let(:params) { {} }

        it 'sorts' do
          result = found_branches

          expect(result.first.name).to eq("'test'")
        end
      end

      context 'when sorting by recently_updated' do
        let(:params) { { sort: 'updated_desc' } }

        it 'sorts' do
          result = found_branches

          recently_updated_branch = repository.branches.max do |a, b|
            repository.commit(a.dereferenced_target).committed_date <=>
              repository.commit(b.dereferenced_target).committed_date
          end

          expect(result.first.name).to eq(recently_updated_branch.name)
        end
      end

      context 'when sorting by last_updated' do
        let(:params) { { sort: 'updated_asc' } }

        it 'sorts' do
          result = found_branches

          expect(result.first.name).to eq('feature')
        end
      end
    end

    context 'when filtering only' do
      context 'when filtering by name' do
        let(:params) { { search: 'fix' } }

        it 'filters branches' do
          result = found_branches

          expect(result.first.name).to eq('fix')
          expect(result.count).to eq(1)
        end
      end

      context 'when filtering by name ignoring letter case' do
        let(:params) { { search: 'FiX' } }

        it 'filters branches' do
          result = found_branches

          expect(result.first.name).to eq('fix')
          expect(result.count).to eq(1)
        end
      end

      context 'when filtering by string' do
        let(:params) { { search: 'add' } }

        it 'returns all branches contain name' do
          result = found_branches

          result.each do |branch|
            expect(branch.name).to include('add')
          end
          expect(result.count).to eq(5)
        end
      end

      context 'when filtering by name that begins with' do
        let(:params) { { search: '^feature_' } }

        it 'filters branches' do
          expect(::Gitlab::UntrustedRegexp).to receive(:new).with('^feature_').once.and_call_original

          result = found_branches

          expect(result.first.name).to eq('feature_conflict')
          expect(result.count).to eq(1)
        end
      end

      context 'when filtering by name that ends with' do
        let(:params) { { search: 'feature$' } }

        it 'filters branches' do
          expect(::Gitlab::UntrustedRegexp).to receive(:new).with('feature$').once.and_call_original

          result = found_branches

          expect(result.first.name).to eq('feature')
          expect(result.count).to eq(1)
        end
      end

      context 'when filtering by name with wildcard' do
        let(:params) { { search: 'f*e' } }

        it 'filters branches' do
          escaped_regex = 'f.*?e'
          expect(::Gitlab::UntrustedRegexp).to receive(:new).with(escaped_regex).once.and_call_original

          result = found_branches

          expect(result.first.name).to eq('2-mb-file')
          expect(result.count).to eq(30)
        end
      end

      context 'when filtering by mixed regex operators' do
        let(:params) { { search: '^f*e$' } }

        it 'filters branches' do
          escaped_regex = '^f.*?e$'
          expect(::Gitlab::UntrustedRegexp).to receive(:new).with(escaped_regex).once.and_call_original

          result = found_branches

          expect(result.first.name).to eq('feature')
          expect(result.count).to eq(1)
        end
      end

      context 'when filtering by invalid regex' do
        let(:params)  { { regex: '[' } }

        it { expect { found_branches }.to raise_error(RegexpError) }
      end

      context 'when filtering by `|` regex' do
        let(:params) { { regex: 'audio|add-ipython-files' } }

        it 'filters branches' do
          branches = found_branches
          expect(branches.first.name).to eq('add-ipython-files')
          expect(branches.second.name).to eq('audio')
          expect(branches.count).to eq(2)
        end
      end

      context 'when filtering by exclude name' do
        let(:params) { { regex: '^[^a]' } }

        it 'filters branches' do
          result = found_branches
          result.each do |branch|
            expect(branch.name).not_to start_with('a')
          end
        end
      end

      context 'when filtering by name with multiple wildcards' do
        let(:params) { { search: 'f*a*e' } }

        it 'filters branches' do
          escaped_regex = 'f.*?a.*?e'
          expect(::Gitlab::UntrustedRegexp).to receive(:new).with(escaped_regex).once.and_call_original

          result = found_branches

          expect(result.first.name).to eq('after-create-delete-modify-move')
          expect(result.count).to eq(11)
        end
      end

      context 'with an unknown name' do
        let(:params) { { search: 'random' } }

        it 'does not find any branch' do
          result = found_branches

          expect(result.count).to eq(0)
        end
      end

      context 'when filtering by nonexistent name that begins with' do
        let(:params) { { search: '^nope' } }

        it 'filters branches' do
          result = found_branches

          expect(result.count).to eq(0)
        end
      end

      context 'when filtering by nonexistent name that ends with' do
        let(:params) { { search: 'nope$' } }

        it 'filters branches' do
          result = found_branches

          expect(result.count).to eq(0)
        end
      end

      context 'when filtering by nonexistent name with wildcard' do
        let(:params) { { search: 'zz*asdf' } }

        it 'filters branches' do
          escaped_regex = 'zz.*?asdf'
          expect(::Gitlab::UntrustedRegexp).to receive(:new).with(escaped_regex).once.and_call_original

          result = found_branches

          expect(result.count).to eq(0)
        end
      end
    end

    context 'when filtering and sorting' do
      context 'when filtering by name and sorting by recently_updated' do
        let(:params) { { sort: 'updated_desc', search: 'feat' } }

        it 'filters branches' do
          result = found_branches

          expect(result.first.name).to eq('feature_conflict')
          expect(result.count).to eq(2)
        end
      end

      context 'when filtering by name and sorting by recently_updated, with exact matches first' do
        let(:params) { { sort: 'updated_desc', search: 'feature' } }

        it 'filters branches' do
          result = found_branches

          expect(result.first.name).to eq('feature')
          expect(result.second.name).to eq('feature_conflict')
          expect(result.count).to eq(2)
        end
      end

      context 'when filtering by name and sorting by last_updated' do
        let(:params) { { sort: 'updated_asc', search: 'feature' } }

        it 'filters branches' do
          result = found_branches

          expect(result.first.name).to eq('feature')
          expect(result.count).to eq(2)
        end
      end
    end

    context 'with gitaly pagination' do
      subject(:paginated_branches) { branch_finder.execute(gitaly_pagination: true) }

      context 'when using page_token and per_page' do
        let(:params) { { page_token: 'feature', per_page: 2 } }

        it 'filters branches' do
          result = paginated_branches

          expect(result.map(&:name)).to eq(%w[feature_conflict few-commits])
        end
      end

      context 'when using next page_token and per_page' do
        let(:params) { { page_token: 'few-commits', per_page: 2 } }

        it 'filters branches' do
          result = paginated_branches

          expect(result.map(&:name)).to eq(%w[fix flatten-dir])
        end
      end

      context 'when using per_page only' do
        let(:params) { { per_page: 2 } }

        it 'filters branches' do
          result = paginated_branches

          expect(result.map(&:name)).to eq(["'test'", '2-mb-file'])
        end

        context 'when per_page is over the limit' do
          let(:params) { { per_page: 3 } }

          before do
            stub_const('Gitlab::PaginationDelegate::MAX_PER_PAGE', 2)
          end

          it 'limits the maximum number of elements' do
            result = paginated_branches

            expect(result.map(&:name)).to match_array(["'test'", '2-mb-file'])
          end
        end
      end

      context 'when using page_token only' do
        let(:params) { { page_token: 'feature' } }

        it 'raises an error' do
          expect do
            paginated_branches
          end.to raise_error(/could not find page token/)
        end
      end

      context 'with pagination and sort' do
        context 'when using per_page' do
          let(:params) { { sort: 'updated_asc', per_page: 5 } }

          it 'filters branches' do
            result = paginated_branches

            expect(result.map(&:name)).to eq(%w[feature improve/awesome merge-test markdown feature_conflict])
          end
        end

        context 'when using page_token and per_page' do
          let(:params) { { sort: 'updated_asc', page_token: 'improve/awesome', per_page: 2 } }

          it 'filters branches' do
            result = paginated_branches

            expect(result.map(&:name)).to eq(%w[merge-test markdown])
          end
        end
      end

      context 'with pagination and search' do
        let(:params) { { page_token: 'feature', per_page: 2, search: '^f' } }

        it 'falls back to default execute and ignore paginations' do
          result = paginated_branches

          expect(result.map(&:name)).to eq(%w[feature feature_conflict few-commits fix flatten-dir])
        end
      end
    end
  end

  describe '#next_cursor' do
    subject { branch_finder.next_cursor }

    it 'always nil before #execute call' do
      is_expected.to be_nil
    end

    context 'when calling #execute' do
      context 'with gitaly pagination' do
        before do
          branch_finder.execute(gitaly_pagination: true)
        end

        context 'without pagination params' do
          it { is_expected.to be_nil }
        end

        context 'with pagination params' do
          let(:params) { { per_page: 5 } }

          it { is_expected.to be_present }

          context 'when all objects can be returned on the same page' do
            let(:params) { { per_page: 100 } }

            it { is_expected.to be_present }
          end
        end
      end

      context 'without gitaly pagination' do
        before do
          branch_finder.execute(gitaly_pagination: false)
        end

        context 'without pagination params' do
          it { is_expected.to be_nil }
        end

        context 'with pagination params' do
          let(:params) { { per_page: 5 } }

          it { is_expected.to be_nil }

          context 'when all objects can be returned on the same page' do
            let(:params) { { per_page: 100 } }

            it { is_expected.to be_nil }
          end
        end
      end
    end
  end

  describe '#total' do
    subject { branch_finder.total }

    it { is_expected.to be_an(Integer) }
    it { is_expected.to eq(repository.branch_count) }
  end
end
