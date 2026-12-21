# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Packages::Helm::ExtractFileMetadataService, feature_category: :package_registry do
  let_it_be(:package_file) { create(:helm_package_file) }

  let(:service) { described_class.new(package_file) }

  let(:expected) do
    {
      'apiVersion' => 'v2',
      'description' => 'File, Block, and Object Storage Services for your Cloud-Native Environment',
      'icon' => 'https://rook.io/images/rook-logo.svg',
      'name' => 'rook-ceph',
      'sources' => ['https://github.com/rook/rook'],
      'version' => 'v1.5.8'
    }
  end

  subject(:result) { service.execute }

  context 'with a valid file' do
    it { is_expected.to eq(expected) }
  end

  context 'without Chart.yaml' do
    let(:entries) { [] }

    before do
      allow_next_instances_of(Gem::Package::TarReader::Entry, 14) do |entry|
        entries << entry
        allow(entry).to receive(:full_name).and_wrap_original do |m, *args|
          "#{m.call(*args)}_suffix"
        end
      end
    end

    it 'raises an error after reading the full name of each entry once', :aggregate_failures do
      expect { result }.to raise_error(described_class::ExtractionError, 'Chart.yaml not found within a directory')

      expect(entries.size).to eq(14)
      expect(entries).to all(have_received(:full_name).once)
    end
  end

  context 'with Chart.yaml at root' do
    let(:entries) { [] }

    before do
      allow_next_instances_of(Gem::Package::TarReader::Entry, 14) do |entry|
        entries << entry
        allow(entry).to receive(:full_name).and_return('Chart.yaml')
      end
    end

    it 'raises an error after reading the full name of each entry once', :aggregate_failures do
      expect { result }.to raise_error(described_class::ExtractionError, 'Chart.yaml not found within a directory')

      expect(entries.size).to eq(14)
      expect(entries).to all(have_received(:full_name).once)
    end
  end

  context 'with an invalid YAML' do
    let(:entries) { [] }
    let(:expected_error_message) do
      'Error while parsing Chart.yaml: (<unknown>): ' \
        'did not find expected node content while parsing a flow node at line 2 column 1'
    end

    before do
      allow_next_instance_of(Gem::Package::TarReader::Entry) do |entry|
        entries << entry
        allow(entry).to receive(:read).and_return('{')
      end
    end

    it 'raises an error after reading the entry', :aggregate_failures do
      expect { result }.to raise_error(described_class::ExtractionError, expected_error_message)

      expect(entries.size).to eq(1)
      expect(entries.first).to have_received(:read).once
    end
  end

  context 'with a Chart.yaml that has a malformed YAML tag' do
    where(:chart_yaml, :expected_error_message) do
      [
        ['description: !str {str: [1], x: 1}',
          'Error while parsing Chart.yaml: Invalid tag: expected a String for str, got Array'],
        ['description: !float ~', "Error while parsing Chart.yaml: can't convert nil into Float"],
        ['description: !float abc', 'Error while parsing Chart.yaml: invalid value for Float(): "abc"']
      ]
    end

    with_them do
      before do
        allow_next_instance_of(Gem::Package::TarReader::Entry) do |entry|
          allow(entry).to receive(:read).and_return(chart_yaml)
        end
      end

      it 'raises an extraction error' do
        expect { result }.to raise_error(described_class::ExtractionError, expected_error_message)
      end
    end
  end

  context 'with a corrupted Chart.yaml of incorrect size' do
    let(:helm_fixture_path) { expand_fixture_path('packages/helm/corrupted_chart.tgz') }
    let(:expected_error_message) { 'Chart.yaml too big' }

    before do
      allow(Zlib::GzipReader).to receive(:new).and_return(Zlib::GzipReader.new(File.open(helm_fixture_path)))
    end

    it 'raises an error with the expected message' do
      expect { result }.to raise_error(
        ::Packages::Helm::ExtractFileMetadataService::ExtractionError, expected_error_message
      )
    end
  end
end
