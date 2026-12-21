# frozen_string_literal: true

require 'spec_helper'

RSpec.describe PathLock, feature_category: :source_code_management do
  let_it_be(:path_lock) { create(:path_lock, path: 'app/models') }
  let_it_be(:another_path_lock) do
    create(:path_lock, path: 'app', user: path_lock.user,
      project: create(:project, namespace: path_lock.project.namespace))
  end

  let(:project) { path_lock.project }

  context 'with relations' do
    it { is_expected.to belong_to(:project) }
    it { is_expected.to belong_to(:user) }
  end

  context 'with validations' do
    it { is_expected.to validate_presence_of(:user) }
    it { is_expected.to validate_presence_of(:project) }
    it { is_expected.to validate_presence_of(:path) }
    it { is_expected.to validate_uniqueness_of(:path).scoped_to(:project_id) }

    describe '#path_unique_validation' do
      it "is not valid because of upstream lock" do
        path_lock = build :path_lock, path: 'app/models/user.rb', project: project
        expect(path_lock.valid?).to be_falsey
        expect(path_lock.errors[:path].first).to match("upstream lock")
      end

      it "is not valid because of downstream lock" do
        path_lock = build :path_lock, path: 'app', project: project
        expect(path_lock.valid?).to be_falsey
        expect(path_lock.errors[:path].first).to match("downstream lock")
      end

      it "is valid when an existing lock only shares a name prefix" do
        path_lock = build :path_lock, path: 'app/mod', project: project
        expect(path_lock).to be_valid
      end
    end
  end

  describe 'downstream?' do
    it "returns true" do
      expect(path_lock.downstream?("app")).to be_truthy
    end

    it "returns false" do
      expect(path_lock.downstream?("app/models")).to be_falsey
    end

    it "returns false" do
      expect(path_lock.downstream?("app/models/user.rb")).to be_falsey
    end
  end

  describe 'upstream?' do
    it "returns true" do
      expect(path_lock.upstream?("app/models/user.rb")).to be_truthy
    end

    it "returns false" do
      expect(path_lock.upstream?("app/models")).to be_falsey
    end

    it "returns false" do
      expect(path_lock.upstream?("app")).to be_falsey
    end
  end

  describe 'exact?' do
    it "returns true" do
      expect(path_lock.exact?("app/models")).to be_truthy
    end

    it "returns false" do
      expect(path_lock.exact?("app")).to be_falsey
    end
  end

  describe '.for_paths' do
    it 'filters path locks by passed' do
      expect(described_class.for_paths(['app'])).to eq([another_path_lock])
      expect(described_class.for_paths(['app/models'])).to eq([path_lock])
    end
  end

  describe '.related_to_path' do
    let_it_be(:project) { create(:project) }
    let_it_be(:directory_lock) { create(:path_lock, project: project, path: 'lib/gitlab') }
    let_it_be(:file_lock) { create(:path_lock, project: project, path: 'app/models/user.rb') }
    let_it_be(:sibling_prefix_lock) { create(:path_lock, project: project, path: 'app/modelsx') }

    subject(:related_locks) { project.path_locks.related_to_path(path) }

    context 'when the path is locked' do
      let(:path) { 'app/models/user.rb' }

      it { is_expected.to contain_exactly(file_lock) }
    end

    context 'when a parent directory is locked' do
      let(:path) { 'lib/gitlab/foo/bar.rb' }

      it { is_expected.to contain_exactly(directory_lock) }
    end

    context 'when a path under the directory is locked' do
      let(:path) { 'app/models' }

      it { is_expected.to contain_exactly(file_lock) }
    end

    context 'when the path ends with a slash' do
      let(:path) { 'app/models/' }

      it { is_expected.to contain_exactly(file_lock) }
    end

    context 'when no related path is locked' do
      let(:path) { 'app/controllers' }

      it { is_expected.to be_empty }
    end

    context 'when the path contains LIKE wildcards' do
      let(:path) { 'app/mo_els' }

      it { is_expected.to be_empty }
    end

    context 'when joined with projects' do
      let(:path) { 'app/models' }

      subject(:related_locks) { project.path_locks.joins(:project).related_to_path(path) }

      it { is_expected.to contain_exactly(file_lock) }
    end

    context 'when the path differs only in case' do
      let(:path) { 'App/Models' }

      it { is_expected.to be_empty }
    end
  end

  describe '#for_path' do
    it 'finds the path lock with the given path' do
      expect(described_class.for_path('app')).to eq(another_path_lock)
      expect(described_class.for_path('app/models')).to eq(path_lock)
    end
  end

  describe '.path_and_ancestors' do
    using RSpec::Parameterized::TableSyntax

    where(:path, :tokens) do
      'docs/nested/file.md' | ['docs/nested/file.md', 'docs/nested', 'docs']
      '' | ['']
      '/docs/file.md'       | ['/docs/file.md', '/docs', '']
      'docs//file.md'       | ['docs//file.md', 'docs/', 'docs']
      'docs/file.md/'       | ['docs/file.md', 'docs']
      '/' | ['']
    end

    with_them do
      it 'preserves leaf-first tokens and existing string handling' do
        expect(described_class.path_and_ancestors(path)).to eq(tokens)
      end
    end
  end

  describe '.for_paths_and_ancestors' do
    using RSpec::Parameterized::TableSyntax

    subject(:matching_locks) { project.path_locks.for_paths_and_ancestors(paths) }

    where(:paths, :matches) do
      ['app/models']                                  | true
      ['app/models/user.rb']                          | true
      ['app/models/nested/user.rb']                   | true
      ['app/models-extra/user.rb']                    | false
      ['app/models_extra/user.rb']                    | false
      ['app']                                         | false
      []                                              | false
      ['app/models/user.rb', 'app/models/project.rb', 'app/models/user.rb'] | true
    end

    with_them do
      it 'matches only exact paths and ancestors in the project' do
        expect(matching_locks).to match_array(matches ? [path_lock] : [])
      end
    end

    it 'matches a top-level ancestor' do
      expect(another_path_lock.project.path_locks.for_paths_and_ancestors(['app/models/user.rb']))
        .to contain_exactly(another_path_lock)
    end

    it 'deduplicates shared ancestors before querying' do
      expect(described_class).to receive(:for_paths)
        .with(['app/models/user.rb', 'app/models', 'app', 'app/models/project.rb']).and_call_original

      described_class.for_paths_and_ancestors(['app/models/user.rb', 'app/models/project.rb', 'app/models/user.rb'])
    end

    context 'with literal SQL wildcard characters' do
      let_it_be(:literal_lock) do
        create(:path_lock, project: path_lock.project, user: path_lock.user, path: 'docs%_')
      end

      it 'matches the literal ancestor without matching wildcard substitutions' do
        create(:path_lock, project: project, user: path_lock.user, path: 'docs-extra')

        expect(project.path_locks.for_paths_and_ancestors(['docs%_/file.md'])).to contain_exactly(literal_lock)
        expect(project.path_locks.for_paths_and_ancestors(['docs-other/file.md'])).to be_empty
      end
    end

    context 'with overlapping locks #security' do
      let_it_be(:other_user) { create(:user) }
      let_it_be(:owned_leaf) do
        # Model validation prevents overlap; simulate inconsistent historical data.
        build(:path_lock, project: path_lock.project, user: other_user, path: 'app/models/user.rb').tap do |lock|
          lock.save!(validate: false)
        end
      end

      it 'retains the foreign ancestor when excluding the leaf owner' do
        expect(project.path_locks.for_paths_and_ancestors(['app/models/user.rb']).not_for_users(other_user))
          .to contain_exactly(path_lock)
      end

      it 'excludes every matching lock owned by the user' do
        expect(project.path_locks.for_paths_and_ancestors(['app/models/project.rb']).not_for_users(path_lock.user))
          .to be_empty
      end

      it 'does not include the same locked path from another project' do
        create(:path_lock, project: create(:project), user: other_user, path: 'app/models/user.rb')

        expect(project.path_locks.for_paths_and_ancestors(['app/models/user.rb']))
          .to contain_exactly(path_lock, owned_leaf)
      end
    end
  end
end
