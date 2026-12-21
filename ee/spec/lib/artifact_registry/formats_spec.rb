# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe ArtifactRegistry::Formats, :aggregate_failures, feature_category: :artifact_registry do
  using RSpec::Parameterized::TableSyntax

  describe '.package_class' do
    subject(:package_class) { described_class.package_class(format_name) }

    where(:format_name, :expected_class) do
      'maven'  | ArtifactRegistry::MavenPackage
      'npm'    | ArtifactRegistry::NpmPackage
      'debian' | ArtifactRegistry::DebianPackage
      'rpm'    | ArtifactRegistry::RpmPackage
      'go'     | ArtifactRegistry::GoPackage
    end

    with_them do
      it 'returns the package value-object class for the format' do
        expect(package_class).to eq(expected_class)
      end
    end

    context 'with a format the package routes do not serve' do
      where(format_name: [nil, '', 'docker', 'oci', 'not-a-format'])

      with_them do
        it 'names the package formats' do
          expect { package_class }.to raise_error(ArgumentError, 'format must be one of: maven, npm, debian, rpm, go')
        end
      end
    end

    context 'with a package format registered without a package class' do
      let(:format_name) { 'test-format' }

      before do
        test_format = described_class::Format.new(
          name: 'test-format', collection: 'packages', package_class: nil, file_class: nil,
          version_statistics: false, artifact_filters: []
        )
        stub_const('ArtifactRegistry::Formats::REGISTRY', described_class::REGISTRY.merge('test-format' => test_format))
        stub_const('ArtifactRegistry::Formats::PACKAGE_FORMATS', %w[maven npm debian rpm go test-format])
      end

      it 'raises ArgumentError rather than returning nil' do
        expect { package_class }.to raise_error(ArgumentError, 'format test-format has no package_class')
      end
    end
  end

  describe '.file_class' do
    subject(:file_class) { described_class.file_class(format_name) }

    where(:format_name, :expected_class) do
      'maven' | ArtifactRegistry::MavenFile
      'npm'   | ArtifactRegistry::NpmFile
    end

    with_them do
      it 'returns the file value-object class for the format' do
        expect(file_class).to eq(expected_class)
      end
    end

    context 'with a format the package routes do not serve' do
      where(format_name: [nil, '', 'docker', 'oci', 'not-a-format'])

      with_them do
        it 'names the package formats' do
          expect { file_class }.to raise_error(ArgumentError, 'format must be one of: maven, npm, debian, rpm, go')
        end
      end
    end

    context 'with a package format whose versions carry no files' do
      where(:format_name) { %w[debian rpm go] }

      with_them do
        it 'raises ArgumentError naming the missing file class rather than returning nil' do
          expect { file_class }.to raise_error(ArgumentError, "format #{format_name} has no file_class")
        end
      end
    end
  end

  describe '.collection' do
    subject(:collection) { described_class.collection(format_name) }

    where(:format_name, :expected_collection) do
      'maven'  | 'packages'
      'npm'    | 'packages'
      'debian' | 'packages'
      'rpm'    | 'packages'
      'go'     | 'packages'
      'docker' | 'images'
      'oci'    | 'images'
    end

    with_them do
      it 'returns the collection segment for the format' do
        expect(collection).to eq(expected_collection)
      end
    end

    context 'with a format no artifact route serves' do
      where(format_name: [nil, '', 'not-a-format'])

      with_them do
        it 'names every artifact format' do
          expect { collection }
            .to raise_error(ArgumentError, 'format must be one of: maven, npm, debian, rpm, go, docker, oci')
        end
      end
    end

    context 'with a format registered under neither the packages nor the images collection' do
      let(:format_name) { 'test-format' }

      before do
        test_format = described_class::Format.new(
          name: 'test-format', collection: 'package', package_class: nil, file_class: nil,
          version_statistics: false, artifact_filters: []
        )
        stub_const('ArtifactRegistry::Formats::REGISTRY', described_class::REGISTRY.merge('test-format' => test_format))
      end

      it 'raises ArgumentError rather than returning the unknown collection' do
        expect { collection }
          .to raise_error(ArgumentError, 'format must be one of: maven, npm, debian, rpm, go, docker, oci')
      end
    end
  end

  describe '.artifact_filters' do
    subject(:artifact_filters) { described_class.artifact_filters(format_name) }

    where(:format_name, :expected_filters) do
      'maven'  | []
      'npm'    | []
      'debian' | []
      'rpm'    | %i[search]
      'go'     | []
      'docker' | []
      'oci'    | []
    end

    with_them do
      it 'returns the filters the format list takes' do
        expect(artifact_filters).to eq(expected_filters)
        expect(artifact_filters).to be_frozen
      end
    end

    context 'with a format no artifact route serves' do
      let(:format_name) { 'not-a-format' }

      it 'names every artifact format' do
        expect { artifact_filters }
          .to raise_error(ArgumentError, 'format must be one of: maven, npm, debian, rpm, go, docker, oci')
      end
    end
  end

  describe '.refused_artifact_filter' do
    subject(:refused) { described_class.refused_artifact_filter(allowed, filters) }

    where(:allowed, :filters, :expected) do
      time = Time.utc(2026, 7, 1)

      [
        [[], {}, nil],
        [[], { search: nil, size_min: nil }, nil],
        [[], { search: 'hello' }, :search],
        [%i[search], { search: 'hello' }, nil],
        [%i[search], { search: 'hello', created_before: time }, :created_before],
        [%i[published], { created_after: time, created_before: time }, nil],
        [%i[published], { created_after: time, last_downloaded_before: time }, :last_downloaded_before],
        [%i[last_downloaded], { last_downloaded_before: time }, nil],
        [%i[size], { size_min: 0, size_max: 1024 }, nil],
        [%i[search published], { size_max: 1024 }, :size_max],
        [described_class::ARTIFACT_FILTER_KEYWORDS.keys, { unknown: 1 }, :unknown]
      ]
    end

    with_them do
      it 'returns the first keyword given a value that no allowed filter sends' do
        expect(refused).to eq(expected)
      end
    end

    context 'with an allowed filter the keyword table does not define' do
      it 'raises rather than allowing nothing for it' do
        expect { described_class.refused_artifact_filter(%i[serach], { search: 'hello' }) }
          .to raise_error(KeyError)
      end
    end
  end

  describe 'the images list' do
    it 'takes no size filter on any image format' do
      expect(described_class::IMAGE_FORMATS.map { |format| described_class.artifact_filters(format) })
        .to all(satisfy { |filters| filters.exclude?(:size) })
    end
  end
end
