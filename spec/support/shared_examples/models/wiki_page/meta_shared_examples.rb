# frozen_string_literal: true

RSpec.shared_examples 'creating wiki page meta record examples' do
  let(:old_title)       { generate(:wiki_page_title) }
  let(:last_known_slug) { generate(:sluggified_title) }
  let(:current_slug)    { wiki_page.slug }
  let(:title)           { wiki_page.title }
  let(:wiki_page)       { create(:wiki_page, container: container) }

  def find_record
    described_class.find_or_create(last_known_slug, wiki_page)
  end

  def create_previous_version(
    title: old_title, slug: last_known_slug,
    date: wiki_page.version.commit.committed_date)
    create(
      :wiki_page_meta,
      title: title, container: container,
      created_at: date, updated_at: date,
      canonical_slug: slug
    )
  end

  def create_context
    # Ensure that we behave nicely with respect to other containers
    # We have:
    #  - page in other container with same canonical_slug
    create(:wiki_page_meta, container: other_container, canonical_slug: wiki_page.slug)

    #  - page in same container with different canonical_slug, but with
    #    an old slug that = canonical_slug
    different_slug = generate(:sluggified_title)
    create(:wiki_page_meta, container: container, canonical_slug: different_slug)
      .slugs.create!(slug: wiki_page.slug)
  end

  describe 'when there are problems' do
    context 'when the slug is too long' do
      let(:last_known_slug) { FFaker::Lorem.characters(2050) }

      it 'raises an error' do
        expect { find_record }.to raise_error ActiveRecord::ValueTooLong
      end
    end

    context 'when a conflicting meta record exists with the same slug' do
      let!(:wiki_page_meta) do
        create(:wiki_page_meta, container: container, canonical_slug: last_known_slug)
      end

      let!(:conflicting_record) { create(:wiki_page_meta, container: container, canonical_slug: 'foobar') }
      let!(:todo) { create(:todo, target: conflicting_record) }

      before do
        slug = conflicting_record.slugs.first
        slug[:slug] = current_slug
        slug.save!
      end

      it 'finds the record' do
        expect(find_record).to eq(wiki_page_meta).or eq(conflicting_record)
      end

      it 'destroys one of the records' do
        expect { find_record }.to change { WikiPage::Meta.count }.by(-1)
      end
    end

    context 'when a conflicting meta record exists with old slug' do
      let!(:wiki_page_meta) do
        create(:wiki_page_meta, container: container, canonical_slug: last_known_slug)
      end

      let!(:conflicting_record) { create(:wiki_page_meta, container: container, canonical_slug: current_slug) }
      let!(:todo) { create(:todo, target: conflicting_record) }

      it 'finds the record' do
        expect(find_record).to eq(wiki_page_meta)
      end

      it 'destroys one of the records' do
        expect { find_record }.to change { WikiPage::Meta.count }.by(-1)
      end

      it 'moves associated todos from the destroyed record' do
        expect { find_record }.to change { todo.reload.target }.from(conflicting_record).to(wiki_page_meta)
      end
    end

    context 'when the wiki page is not valid' do
      let(:wiki_page) { build(:wiki_page, container: container, title: nil) }

      it 'raises an error' do
        expect { find_record }.to raise_error(described_class::WikiPageInvalid)
      end
    end
  end

  describe '#readable_by?' do
    let(:meta) { create(:wiki_page_meta, container: container, canonical_slug: current_slug) }
    let_it_be(:user, freeze: false) { create(:user) }

    subject { meta.readable_by?(user) }

    context 'when user is a member' do
      before do
        container.add_developer(user)
      end

      it { is_expected.to be true }
    end

    context 'when user is not a member' do
      it { is_expected.to be false }
    end
  end
end

RSpec.shared_examples 'finding or creating wiki page meta records for a list of pages' do
  let!(:existing_meta) { create(:wiki_page_meta, :for_wiki_page, container: container) }
  let!(:missing_page) { create(:wiki_page, container: container) }
  let(:existing_page) { container.wiki.find_page(existing_meta.canonical_slug) }

  let(:wiki) { container.wiki }

  subject(:find_records) { described_class.find_or_create_for_pages(wiki, [missing_page, existing_page]) }

  it 'returns a record for each page in order', :aggregate_failures do
    metas = find_records

    expect(metas.map(&:canonical_slug)).to eq([missing_page.slug, existing_page.slug])
    expect(metas.last).to eq(existing_meta)
  end

  it 'creates records for pages without one' do
    expect { find_records }.to change { described_class.count }.by(1)
  end

  it 'does not update existing records' do
    existing_meta.update_columns(title: 'stale title')

    expect(find_records.last.title).to eq('stale title')
  end

  it 'preloads the last versions of only the pages without a record, in one batch' do
    other_missing_page = create(:wiki_page, container: container)

    expect(wiki).to receive(:preload_last_versions).with([missing_page, other_missing_page]).once.and_call_original

    described_class.find_or_create_for_pages(wiki, [missing_page, existing_page, other_missing_page])
  end

  it 'ignores records with the same canonical slug in other containers' do
    other_meta = create(:wiki_page_meta, container: other_container, canonical_slug: existing_page.slug)

    expect(described_class).to receive(:find_or_create).once.and_call_original
    expect(find_records).not_to include(other_meta)
  end

  context 'when every page has a record' do
    before do
      missing_page.find_or_create_meta
    end

    it 'loads them with their canonical slugs and container in one query' do
      recorder = ActiveRecord::QueryRecorder.new(skip_cached: false) do
        find_records.each do |meta|
          meta.canonical_slug
          meta.container
        end
      end

      expect(recorder.count).to eq(1)
    end
  end

  context 'when two records share a canonical slug' do
    let!(:conflicting_meta) { create(:wiki_page_meta, container: container, canonical_slug: 'foobar') }

    before do
      conflicting_meta.slugs.first.update!(slug: existing_meta.canonical_slug)
    end

    it 'resolves the conflict through .find_or_create', :aggregate_failures do
      expect(described_class).to receive(:find_or_create).twice.and_call_original

      expect(find_records.last.canonical_slug).to eq(existing_page.slug)
      expect(described_class.where(id: [existing_meta, conflicting_meta])).to be_one
    end
  end
end
