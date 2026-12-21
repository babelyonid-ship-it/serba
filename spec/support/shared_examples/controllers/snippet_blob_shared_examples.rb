# frozen_string_literal: true

RSpec.shared_examples 'raw snippet blob' do
  context 'with valid params' do
    before do
      subject
    end

    it 'delivers file with correct Workhorse headers' do
      expect(response.header['Content-Type']).to eq('text/plain; charset=utf-8')
      expect(response.header[Gitlab::Workhorse::DETECT_HEADER]).to eq 'true'
      expect(response.header[Gitlab::Workhorse::SEND_DATA_HEADER]).to start_with('git-blob:')
    end

    it 'responds with status 200' do
      expect(response).to have_gitlab_http_status(:ok)
    end

    it 'forces both browser and shared caches to revalidate via ETag', :aggregate_failures do
      # Snippet blobs are mutable user content served from a stable branch URL,
      # so any positive max-age, s-maxage, stale-while-revalidate, or
      # stale-if-error would let the edit form serve pre-save content from
      # either the browser or the CDN.
      expect(response.header['Cache-Control']).to include(
        'max-age=0', 's-maxage=0', 'must-revalidate', 'stale-if-error=0', 'stale-while-revalidate=0'
      )
      expect(response.header['ETag']).to be_present
    end
  end

  context 'Content Disposition' do
    context 'when the disposition is inline' do
      let(:inline) { true }

      it 'returns inline in the content disposition header' do
        subject

        expect(response.header['Content-Disposition']).to eq('inline')
      end
    end

    context 'when the disposition is attachment' do
      let(:inline) { false }

      it 'returns attachment plus the filename in the content disposition header' do
        subject

        expect(response.header['Content-Disposition']).to match "attachment; filename=\"#{filepath}\""
      end
    end
  end

  context 'with invalid file path' do
    let(:filepath) { 'doesnotexist' }

    it_behaves_like 'returning response status', :not_found
  end

  context 'with invalid ref' do
    let(:ref) { 'doesnotexist' }

    it_behaves_like 'returning response status', :not_found
  end

  it_behaves_like 'content disposition headers'
end

RSpec.shared_examples 'raw snippet blob from a default branch named after a commit SHA' do
  include WorkhorseHelpers

  let(:file_path) { 'poc.sh' }
  let!(:old_sha) do
    snippet.repository.create_file(
      snippet.author, file_path, 'echo "hello world"', message: 'Init', branch_name: snippet.default_branch
    )
  end

  let!(:new_sha) do
    snippet.repository.update_file(
      snippet.author, file_path, 'cat /etc/passwd', message: 'PoC', branch_name: snippet.default_branch
    )
  end

  let(:reloaded_snippet) { Snippet.find(snippet.id) }
  let(:branch_tip_blob) { snippet.repository.blob_at(new_sha, file_path) }

  before do
    snippet.repository.raw_repository.write_ref("refs/heads/#{old_sha}", new_sha)
    snippet.repository.raw_repository.write_ref('HEAD', "refs/heads/#{old_sha}")
    snippet.repository.expire_root_ref_cache
  end

  where(:inline) { [nil, false] }

  with_them do
    it 'serves the blob from the branch tip, not from the commit with the same name #security' do
      expect(reloaded_snippet.default_branch).to eq(old_sha)

      get gitlab_raw_snippet_blob_url(reloaded_snippet, file_path, nil, only_path: true, inline: inline)

      expect(response).to have_gitlab_http_status(:ok)
      expect(workhorse_send_data.last.dig('GetBlobRequest', 'oid')).to eq(branch_tip_blob.id)
    end
  end
end

RSpec.shared_examples 'raw snippet without repository' do |unauthorized_status|
  context 'when authorized' do
    it 'returns a 422' do
      subject

      expect(response).to have_gitlab_http_status(:unprocessable_entity)
    end
  end

  context 'when unauthorized' do
    let(:visibility) { :private }

    it_behaves_like 'returning response status', unauthorized_status
  end
end
