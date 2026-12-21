# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SnippetBlobPresenter, feature_category: :source_code_management do
  let_it_be(:snippet) { create(:personal_snippet, :repository) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- snippet blobs need a git repository

  let(:branch) { snippet.default_branch }
  let(:blob) { snippet.blobs.first }

  describe '#rich_data' do
    let(:data_endpoint_url) { "/-/snippets/#{snippet.id}/raw/#{branch}/#{file}?ref_type=heads" }
    let(:data_raw_dir) { "/-/snippets/#{snippet.id}/raw/#{branch}/" }

    before do
      allow_next_instance_of(described_class) do |instance|
        allow(instance).to receive(:current_user).and_return(nil)
      end

      blob.name = File.basename(file)
      blob.path = file
    end

    subject(:rich_data_html) { described_class.new(blob).rich_data }

    context 'with PersonalSnippet' do
      context 'when blob is binary' do
        let(:file) { 'files/images/logo-black.png' }
        let(:blob) { blob_at(file) }

        it 'returns the HTML associated with the binary' do
          expect(rich_data_html).to include('file-content image_file')
        end
      end

      context 'with markdown format' do
        let(:file) { 'README.md' }
        let(:blob) { blob_at(file) }

        it 'returns rich markdown content' do
          expect(rich_data_html).to include('file-content js-markup-content md')
        end
      end

      context 'with notebook format' do
        let(:file) { 'test.ipynb' }

        it 'returns rich notebook content' do
          expect(rich_data_html.strip).to eq %(<div class="file-content" data-endpoint="#{data_endpoint_url}" data-relative-raw-path="#{data_raw_dir}" id="js-notebook-viewer"></div>)
        end
      end

      context 'with openapi format' do
        let(:file) { 'openapi.yml' }

        it 'returns rich openapi content' do
          expect(rich_data_html).to eq %(<div class="file-content" data-endpoint="#{data_endpoint_url}" id="js-openapi-viewer"></div>\n)
        end
      end

      context 'with svg format' do
        let(:file) { 'files/images/wm.svg' }
        let(:blob) { blob_at(file) }

        it 'returns rich svg content' do
          result = Nokogiri::HTML::DocumentFragment.parse(rich_data_html)
          image_tag = result.search('img').first

          expect(image_tag.attr('src')).to include("data:#{blob.mime_type};base64")
          expect(image_tag.attr('alt')).to eq(File.basename(file))
        end
      end

      context 'with other format' do
        let(:file) { 'test' }

        it 'does not return no rich content' do
          expect(rich_data_html).to be_nil
        end
      end

      context 'when the blob is over the rich viewer size limit' do
        let(:file) { 'README.md' }
        let(:blob) { blob_at(file) }

        before do
          allow(blob).to receive(:raw_size).and_return(blob.rich_viewer.size_limit + 1)
        end

        it 'returns no rich content' do
          expect(rich_data_html).to be_nil
        end
      end
    end
  end

  shared_examples 'snippet blob reference redaction' do
    context 'when the viewer cannot see the confidential issue' do
      subject(:rich_data) { described_class.new(blob, current_user: unauthorized_user).rich_data }

      it 'renders the public reference and redacts the confidential one' do
        doc = Nokogiri::HTML.fragment(rich_data)
        links = doc.css('a[data-reference-type="issue"]')

        expect(links.size).to eq(1)
        expect(links[0]['data-iid'].to_i).to eq(public_issue.iid)
      end
    end

    context 'when the viewer can see the confidential issue' do
      subject(:rich_data) { described_class.new(blob, current_user: authorized_user).rich_data }

      it 'renders both references' do
        doc = Nokogiri::HTML.fragment(rich_data)
        links = doc.css('a[data-reference-type="issue"]')

        iids = links.map { |link| link['data-iid'].to_i }
        expect(iids).to contain_exactly(public_issue.iid, private_issue.iid)
      end
    end
  end

  describe '#rich_data reference redaction' do
    # Ensure that references in snippet markdown are properly redacted based on
    # user permissions, for both repo-backed blobs and legacy SnippetBlobs.
    # rubocop:disable RSpec/FactoryBot/AvoidCreate -- reference redaction reads issues, project and memberships from the DB
    let_it_be(:ref_project) { create(:project, :public) }
    let_it_be(:public_issue) { create(:issue, project: ref_project) }
    let_it_be(:private_issue) { create(:issue, :confidential, project: ref_project) }
    let_it_be(:unauthorized_user) { create(:user) }
    # rubocop:enable RSpec/FactoryBot/AvoidCreate
    let_it_be(:authorized_user) { ref_project.first_owner }

    let_it_be(:content) { "Reference to #{public_issue.to_reference} and #{private_issue.to_reference}" }

    context 'with a SnippetBlob (no repository)' do
      let_it_be(:snippet) do
        create( # rubocop:disable RSpec/FactoryBot/AvoidCreate -- reference redaction reads the snippet, project and memberships from the DB
          :project_snippet,
          :public,
          project: ref_project,
          author: ref_project.first_owner,
          file_name: 'test.md',
          content: content
        )
      end

      let(:blob) { snippet.blob }

      it 'uses a SnippetBlob (no repository)' do
        expect(snippet.empty_repo?).to be(true)
      end

      it_behaves_like 'snippet blob reference redaction'
    end

    context 'with a repo-backed blob' do
      let_it_be(:snippet) do
        create( # rubocop:disable RSpec/FactoryBot/AvoidCreate -- snippet needs a git repository
          :project_snippet,
          :public,
          :repository,
          project: ref_project,
          author: ref_project.first_owner,
          file_name: 'test.md',
          content: content
        ).tap do |repo_snippet|
          repo_snippet.repository.create_file(
            ref_project.first_owner,
            'test.md',
            content,
            message: 'Add test.md with references',
            branch_name: repo_snippet.default_branch
          )
        end
      end

      let(:blob) { snippet.blobs(['test.md']).first }

      it 'uses a repo-backed blob' do
        expect(snippet.repository_exists?).to be(true)
      end

      it_behaves_like 'snippet blob reference redaction'
    end
  end

  describe '#rich_data include directives' do
    let_it_be(:project_file) { 'secret/canary.txt' }
    let_it_be(:project_file_content) { 'project repository canary' }
    let_it_be(:project) do
      create(:project, :public, :repository).tap do |p| # rubocop:disable RSpec/FactoryBot/AvoidCreate -- needs a real repository
        p.repository.create_file(
          p.first_owner, project_file, project_file_content, message: 'Add canary', branch_name: p.default_branch
        )
      end
    end

    subject(:rich_data) { described_class.new(blob, current_user: nil).rich_data }

    shared_examples 'does not include files from the project repository' do
      it 'does not render the project file content' do
        expect(rich_data).not_to include(project_file_content)
      end
    end

    context 'with a SnippetBlob (no repository)' do
      let(:snippet) do
        create(:project_snippet, :public, project: project, file_name: file_name, content: content) # rubocop:disable RSpec/FactoryBot/AvoidCreate -- snippet belongs to a persisted project
      end

      let(:blob) { snippet.blob }

      context 'with a Markdown include' do
        let(:file_name) { 'test.md' }
        let(:content) { "::include{file=#{project_file}}" }

        it_behaves_like 'does not include files from the project repository'
      end

      context 'with an AsciiDoc include' do
        let(:file_name) { 'test.adoc' }
        let(:content) { "include::#{project_file}[]" }

        it_behaves_like 'does not include files from the project repository'
      end
    end

    context 'with a repo-backed blob' do
      let_it_be(:snippet) do
        create(:project_snippet, :public, :repository, project: project).tap do |repo_snippet| # rubocop:disable RSpec/FactoryBot/AvoidCreate -- needs a real repository
          {
            'test.md' => "::include{file=#{project_file}}\n\n::include{file=included.md}",
            'test.adoc' => "include::#{project_file}[]\n\ninclude::included.md[]",
            'included.md' => 'snippet included content'
          }.each do |path, content|
            repo_snippet.repository.create_file(
              project.first_owner, path, content, message: "Add #{path}", branch_name: repo_snippet.default_branch
            )
          end
        end
      end

      let(:blob) { snippet.blobs([file_name]).first }

      context 'with a Markdown include' do
        let(:file_name) { 'test.md' }

        it_behaves_like 'does not include files from the project repository'

        it 'includes files from the snippet repository' do
          expect(rich_data).to include('snippet included content')
        end
      end

      context 'with an AsciiDoc include' do
        let(:file_name) { 'test.adoc' }

        it_behaves_like 'does not include files from the project repository'

        it 'includes files from the snippet repository' do
          expect(rich_data).to include('snippet included content')
        end
      end
    end
  end

  describe 'route helpers' do
    # rubocop:disable RSpec/FactoryBot/AvoidCreate -- repository-backed snippets need a persisted author and project
    let_it_be(:user)             { create(:user) }
    let_it_be(:project)          { create(:project, developers: user) }
    let_it_be(:personal_snippet) { create(:personal_snippet, :repository, author: user) }
    let_it_be(:project_snippet)  { create(:project_snippet, :repository, project: project, author: user) }
    # rubocop:enable RSpec/FactoryBot/AvoidCreate

    let(:blob) { snippet.blobs.first }

    describe '#raw_path' do
      subject(:raw_path) { described_class.new(blob, current_user: user).raw_path }

      it_behaves_like 'snippet blob raw path', query: '?ref_type=heads'

      context 'with a snippet without a repository' do
        let(:personal_snippet) { build(:personal_snippet, author: user, id: 1) }
        let(:project_snippet)  { build(:project_snippet, project: project, author: user, id: 1) }
        let(:blob) { snippet.blob }

        context 'with ProjectSnippet' do
          let(:snippet) { project_snippet }

          it 'returns the raw project snippet path' do
            expect(raw_path).to eq("/#{project_snippet.project.full_path}/-/snippets/#{project_snippet.id}/raw")
          end
        end

        context 'with PersonalSnippet' do
          let(:snippet) { personal_snippet }

          it 'returns the raw personal snippet path' do
            expect(raw_path).to eq("/-/snippets/#{personal_snippet.id}/raw")
          end
        end
      end
    end

    describe '#raw_plain_data' do
      context "with a plain file" do
        subject(:presenter) { described_class.new(blob, current_user: user) }

        it 'shows raw data for non binary files' do
          expect(presenter.raw_plain_data).to eq(blob.data)
        end
      end

      context "with a binary file" do
        let(:file) { 'files/images/logo-black.png' }
        let(:blob) { blob_at(file) }

        subject(:presenter) { described_class.new(blob, current_user: user) }

        it 'returns nil' do
          expect(presenter.raw_plain_data).to be_nil
        end
      end
    end

    describe '#raw_url' do
      subject(:raw_url) { described_class.new(blob, current_user: user).raw_url }

      before do
        stub_default_url_options(host: 'test.host')
      end

      it_behaves_like 'snippet blob raw url', query: '?ref_type=heads'

      context 'with a snippet without a repository' do
        let(:personal_snippet) { build(:personal_snippet, author: user, id: 1) }
        let(:project_snippet)  { build(:project_snippet, project: project, author: user, id: 1) }
        let(:blob) { snippet.blob }

        context 'with ProjectSnippet' do
          let(:snippet) { project_snippet }

          it 'returns the raw project snippet url' do
            expect(raw_url).to eq("http://test.host/#{project_snippet.project.full_path}/-/snippets/#{project_snippet.id}/raw")
          end
        end

        context 'with PersonalSnippet' do
          let(:snippet) { personal_snippet }

          it 'returns the raw personal snippet url' do
            expect(raw_url).to eq("http://test.host/-/snippets/#{personal_snippet.id}/raw")
          end
        end
      end
    end
  end

  describe 'display data size limit' do
    let(:limit) { 8 }

    before do
      stub_const('Gitlab::Git::Blob::MAX_DATA_DISPLAY_SIZE', limit)
    end

    context 'with a DB-backed SnippetBlob whose content exceeds the limit' do
      # A snippet with no repository resolves its blob from the DB (snippet.content),
      # which is bounded only by snippet_size_limit and bypasses the Gitaly cap.
      let(:content) { "aaaa\nbbbb\ncccc\n" }
      let(:snippet) { build_stubbed(:personal_snippet, file_name: 'test.txt', content: content) }
      let(:blob) { snippet.blob }
      let(:presenter) { described_class.new(blob, current_user: nil) }

      it 'uses a SnippetBlob (no repository)' do
        expect(snippet.empty_repo?).to be(true)
      end

      it 'truncates raw_plain_data to the limit while #size reports the full size', :aggregate_failures do
        expect(presenter.raw_plain_data.bytesize).to eq(limit)
        expect(blob.size).to eq(content.bytesize)
      end

      it 'highlights only the truncated data' do
        expect(Gitlab::Highlight).to receive(:highlight) do |_path, data, **_opts|
          expect(data.bytesize).to eq(limit)
          ''
        end

        presenter.plain_data
      end

      it 'highlights only the requested lines of the truncated data' do
        expect(Gitlab::Highlight).to receive(:highlight) do |_path, data, **_opts|
          expect(data).to eq("aaaa\n")
          ''
        end

        presenter.highlight(to: 1)
      end

      it 'trims lines of the truncated data' do
        expect(Gitlab::Highlight).to receive(:highlight) do |_path, data, **_opts|
          expect(data).to eq("aa\nbb\n")
          ''
        end

        presenter.highlight_and_trim(ellipsis_svg: '', trim_length: 2)
      end
    end

    context 'with a blob already within the limit' do
      let(:snippet) { build_stubbed(:personal_snippet, file_name: 'test.txt', content: 'abc') }
      let(:blob) { snippet.blob }
      let(:presenter) { described_class.new(blob, current_user: nil) }

      it 'returns the data untouched' do
        expect(presenter.raw_plain_data).to eq('abc')
      end
    end
  end

  describe 'request-scoped data field caching', feature_category: :source_code_management do
    let(:blob) { blob_at('README.md') }

    # Two snippets can hold the same file, so blob.id alone collides across them.
    it 'scopes the cache key to the snippet' do
      presenter = described_class.new(blob, current_user: nil)

      expect(presenter.send(:plain_data_cache_key, [])).to eq("SnippetBlobPresenter:plain_data:#{snippet.id}:#{blob.id}:#{blob.path}")
    end

    def present_repeatedly(field, count: 3, blob: self.blob)
      Array.new(count) { described_class.new(blob, current_user: nil).public_send(field) }
    end

    context 'with an active request store', :request_store do
      %i[plain_data raw_plain_data rich_data].each do |field|
        it "returns the same #{field} object across presenter instances", :aggregate_failures do
          results = present_repeatedly(field)

          expect(results.first).to be_present
          expect(results.map(&:object_id).uniq.size).to eq(1)
        end
      end

      it 'highlights plain_data once across presenter instances' do
        expect(Gitlab::Highlight).to receive(:highlight).once.and_call_original

        present_repeatedly(:plain_data)
      end

      it "does not serve one blob's data for another blob", :aggregate_failures do
        changelog = described_class.new(blob_at('CHANGELOG'), current_user: nil)
        readme = described_class.new(blob_at('README.md'), current_user: nil)

        expect(changelog.raw_plain_data).not_to eq(readme.raw_plain_data)
        expect(changelog.plain_data).not_to eq(readme.plain_data)
      end

      it 'caches each data field separately' do
        presenter = described_class.new(blob, current_user: nil)

        expect(presenter.plain_data).not_to eq(presenter.raw_plain_data)
      end

      it 'does not require a current_user for the user-independent fields', :aggregate_failures do
        presenter = described_class.new(blob)

        expect(presenter.plain_data).to be_present
        expect(presenter.raw_plain_data).to be_present
      end

      # Both snippets are seeded from the same bundle, so the same file has the same
      # blob ID in each. rich_data embeds snippet-scoped raw URLs, so a key built from
      # the blob alone would serve one snippet's markup for the other.
      context 'with a second snippet holding the same file' do
        let_it_be(:other_snippet) { create(:personal_snippet, :repository) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- needs a git repository

        let(:file) { 'files/images/logo-black.png' }
        let(:blob) { blob_at(file) }
        let(:other_blob) { other_snippet.repository.blob_at(other_snippet.default_branch, file) }

        it 'keys rich_data per snippet', :aggregate_failures do
          expect(other_blob.id).to eq(blob.id)

          expect(described_class.new(blob, current_user: nil).rich_data)
            .to include("/-/snippets/#{snippet.id}/raw/")
          expect(described_class.new(other_blob, current_user: nil).rich_data)
            .to include("/-/snippets/#{other_snippet.id}/raw/")
        end
      end
    end

    context 'when the request store is inactive' do
      it 'still returns data, recomputing each time', :aggregate_failures do
        expect(Gitlab::SafeRequestStore).not_to be_active
        expect(Gitlab::Highlight).to receive(:highlight).twice.and_call_original

        expect(present_repeatedly(:plain_data, count: 2).uniq.size).to eq(1)
      end
    end
  end

  def blob_at(path)
    snippet.repository.blob_at(branch, path)
  end
end
