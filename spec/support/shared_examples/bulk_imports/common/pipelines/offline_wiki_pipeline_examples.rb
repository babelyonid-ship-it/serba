# frozen_string_literal: true

# Requires `entity`, `portable`, `source_wiki` (a wiki with at least one page) and
# `tracked_wiki_repository` (the record that tracks the portable's wiki repository).
RSpec.shared_examples 'offline wiki pipeline imports a wiki for an entity' do
  let(:tmpdir) { Dir.mktmpdir }
  let(:wiki_bundle_path) { File.join(tmpdir, 'wiki.bundle') }
  let(:tracker) { create(:bulk_import_tracker, entity: entity) }
  let(:context) { BulkImports::Pipeline::Context.new(tracker) }
  let(:wiki) { portable.wiki }
  let(:wiki_repository) { wiki.repository }

  subject(:pipeline) { described_class.new(context) }

  before do
    source_wiki.repository.bundle_to_disk(wiki_bundle_path)

    allow(Dir).to receive(:mktmpdir).with('bulk_imports').and_return(tmpdir)
    allow(pipeline).to receive(:set_source_objects_counter)
  end

  after do
    FileUtils.rm_rf(tmpdir)
  end

  describe 'pipeline parts' do
    it { expect(described_class).to include_module(BulkImports::Pipeline) }
    it { expect(described_class).to include_module(BulkImports::Pipeline::Runner) }
    it { expect(described_class).to include_module(BulkImports::Pipeline::IndexCacheStrategy) }

    it 'is a file extraction pipeline' do
      expect(described_class.file_extraction_pipeline?).to be(true)
    end

    it 'uses the wiki relation' do
      expect(described_class.relation).to eq('wiki')
    end
  end

  describe '#run' do
    before do
      allow(pipeline)
        .to receive(:extract)
        .and_return(BulkImports::Pipeline::ExtractedData.new(data: [wiki_bundle_path]))
    end

    it 'imports the wiki into the destination and removes the tmpdir' do
      expect(wiki_repository).to receive(:create_from_bundle).with(wiki_bundle_path).and_call_original

      pipeline.run

      expect(wiki.list_pages.map(&:slug)).to match_array(source_wiki.list_pages.map(&:slug))
      expect(Dir.exist?(tmpdir)).to be(false)
    end

    it 'skips import if already cached' do
      pipeline.run

      expect(pipeline).not_to receive(:load)

      pipeline.run
    end
  end

  describe '#extract' do
    it 'downloads and extracts the wiki bundle filepath' do
      download_service = instance_double(BulkImports::FileDownloadService)
      decompression_service = instance_double(BulkImports::FileDecompressionService)
      extraction_service = instance_double(BulkImports::ArchiveExtractionService)

      expect(BulkImports::FileDownloadService)
        .to receive(:for_context)
        .with(
          context: context,
          relation: 'wiki',
          tmpdir: tmpdir,
          filename: 'wiki.tar.gz')
        .and_return(download_service)
      expect(BulkImports::FileDecompressionService)
        .to receive(:new)
        .with(tmpdir: tmpdir, filename: 'wiki.tar.gz', context: context)
        .and_return(decompression_service)
      expect(BulkImports::ArchiveExtractionService)
        .to receive(:new)
        .with(tmpdir: tmpdir, filename: 'wiki.tar')
        .and_return(extraction_service)

      expect(download_service).to receive(:execute)
      expect(decompression_service).to receive(:execute)
      expect(extraction_service).to receive(:execute)

      extracted_data = pipeline.extract(context)

      expect(extracted_data.data).to contain_exactly(wiki_bundle_path)
    end
  end

  describe '#load' do
    it 'creates the wiki repository from the bundle and tracks it', :aggregate_failures do
      expect(wiki_repository).to receive(:create_from_bundle).with(wiki_bundle_path).and_call_original

      pipeline.load(context, wiki_bundle_path)

      expect(wiki.list_pages.map(&:slug)).to match_array(source_wiki.list_pages.map(&:slug))
      expect(tracked_wiki_repository).to be_present
    end

    context 'when an empty wiki repository already exists' do
      before do
        wiki.create_wiki_repository
      end

      it 'replaces it with the bundle', :aggregate_failures do
        expect(wiki_repository).to receive(:create_from_bundle).with(wiki_bundle_path).and_call_original

        pipeline.load(context, wiki_bundle_path)

        expect(wiki.list_pages.map(&:slug)).to match_array(source_wiki.list_pages.map(&:slug))
        expect(tracked_wiki_repository).to be_present
      end
    end

    context 'when the wiki repository already has content' do
      before do
        pipeline.load(context, wiki_bundle_path)
      end

      it 'keeps it and does not recreate it', :aggregate_failures do
        expect(wiki_repository).not_to receive(:remove)
        expect(wiki_repository).not_to receive(:create_from_bundle)

        pipeline.load(context, wiki_bundle_path)

        expect(wiki.list_pages.map(&:slug)).to match_array(source_wiki.list_pages.map(&:slug))
      end
    end

    context 'when the repository exists cache is stale', :clean_gitlab_redis_repository_cache do
      it 'creates the wiki repository' do
        wiki_repository.cache.write(:exists?, true)

        pipeline.load(context, wiki_bundle_path)

        expect(wiki_repository.raw_repository.exists?).to be(true)
      end
    end

    context 'when the bundle file does not exist' do
      it 'returns without creating a wiki repository', :aggregate_failures do
        expect(wiki_repository).not_to receive(:create_from_bundle)

        pipeline.load(context, File.join(tmpdir, 'bogus'))

        expect(wiki.repository_exists?).to be(false)
      end
    end

    context 'when path is directory' do
      it 'returns without creating a wiki repository', :aggregate_failures do
        expect(wiki_repository).not_to receive(:create_from_bundle)

        pipeline.load(context, tmpdir)

        expect(wiki.repository_exists?).to be(false)
      end
    end

    context 'when path is symlink' do
      it 'returns without creating a wiki repository', :aggregate_failures do
        symlink = File.join(tmpdir, 'symlink')
        FileUtils.ln_s(wiki_bundle_path, symlink)

        expect(Gitlab::Utils::FileInfo).to receive(:linked?).with(symlink).and_call_original
        expect(wiki_repository).not_to receive(:create_from_bundle)

        pipeline.load(context, symlink)

        expect(wiki.repository_exists?).to be(false)
      end
    end

    context 'when path has multiple hard links' do
      it 'returns without creating a wiki repository', :aggregate_failures do
        FileUtils.link(wiki_bundle_path, File.join(tmpdir, 'hard_link'))

        expect(Gitlab::Utils::FileInfo).to receive(:linked?).with(wiki_bundle_path).and_call_original
        expect(wiki_repository).not_to receive(:create_from_bundle)

        pipeline.load(context, wiki_bundle_path)

        expect(wiki.repository_exists?).to be(false)
      end
    end

    context 'when path is not under tmpdir' do
      it 'raises an error' do
        expect { pipeline.load(context, '/home/test.txt') }
          .to raise_error(StandardError, 'path /home/test.txt is not allowed')
      end
    end

    context 'when path is being traversed' do
      it 'raises an error' do
        expect { pipeline.load(context, File.join(tmpdir, '..')) }
          .to raise_error(Gitlab::PathTraversal::PathTraversalAttackError, 'Invalid path')
      end
    end
  end

  describe '#after_run' do
    it 'removes tmpdir' do
      allow(FileUtils).to receive(:rm_rf).and_call_original
      expect(FileUtils).to receive(:rm_rf).with(tmpdir).and_call_original

      pipeline.after_run(nil)

      expect(Dir.exist?(tmpdir)).to be(false)
    end
  end
end
