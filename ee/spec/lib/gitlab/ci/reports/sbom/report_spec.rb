# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Ci::Reports::Sbom::Report, feature_category: :dependency_management do
  subject(:report) { described_class.new }

  describe '#valid?' do
    context 'when there are no errors' do
      it { is_expected.to be_valid }
    end

    context 'when report contains errors' do
      before do
        report.add_error('error1')
        report.add_error('error2')
      end

      it { is_expected.not_to be_valid }
    end
  end

  describe '#third_party_sbom_support' do
    it 'is false by default' do
      expect(report.third_party_sbom_support).to be(false)
    end

    it 'is the value the report is created with' do
      expect(described_class.new(third_party_sbom_support: true).third_party_sbom_support).to be(true)
    end
  end

  describe '#third_party?' do
    using RSpec::Parameterized::TableSyntax

    let(:gitlab_property) { { 'name' => 'gitlab:meta:schema_version', 'value' => '1' } }
    let(:other_property) { { 'name' => 'other-generator:property', 'value' => '1' } }
    let(:properties) do
      { none: [], other: [other_property], gitlab: [gitlab_property], both: [other_property, gitlab_property] }
        .fetch(recorded_properties)
    end

    subject(:report) do
      described_class.new(third_party_sbom_support: third_party_sbom_support).tap do |report|
        report.metadata.properties = properties
      end
    end

    where(:third_party_sbom_support, :recorded_properties, :third_party) do
      true  | :none   | true
      true  | :other  | true
      true  | :gitlab | false
      true  | :both   | false
      false | :none   | false
      false | :other  | false
      false | :gitlab | false
    end

    with_them do
      it 'is true only with third-party SBOM support and no property that starts with the GitLab prefix' do
        expect(report.third_party?).to be(third_party)
      end
    end
  end

  describe '#incomplete_graph?' do
    using RSpec::Parameterized::TableSyntax

    let(:properties) do
      {
        none: nil,
        incomplete: [{ 'name' => 'gitlab:dependency_scanning:incomplete_graph', 'value' => 'true' }],
        complete: [{ 'name' => 'gitlab:dependency_scanning:incomplete_graph', 'value' => 'false' }],
        other: [{ 'name' => 'gitlab:meta:schema_version', 'value' => 'true' }]
      }.fetch(recorded_properties)
    end

    subject(:report) { described_class.new.tap { |report| report.metadata.properties = properties } }

    where(:recorded_properties, :incomplete_graph) do
      :none       | false
      :incomplete | true
      :complete   | false
      :other      | false
    end

    with_them do
      it 'is true only when the incomplete graph property is true' do
        expect(report.incomplete_graph?).to be(incomplete_graph)
      end
    end
  end

  describe '#add_error' do
    it 'appends errors to a list' do
      report.add_error('error1')
      report.add_error('error2')

      expect(report.errors).to match_array(%w[error1 error2])
    end
  end

  describe '#set_source' do
    let_it_be(:source, freeze: false) { create(:ci_reports_sbom_source) }

    it 'stores the source' do
      report.set_source(source)

      expect(report.source).to eq(source)
    end
  end

  describe '#add_component' do
    let_it_be(:components, freeze: false) { create_list(:ci_reports_sbom_component, 3) }

    it 'appends components to a list' do
      components.each { |component| report.add_component(component) }

      expect(report.components).to match_array(components)
    end
  end

  describe 'ensure_ancestors!' do
    let_it_be(:components, freeze: false) { create_list(:ci_reports_sbom_component, 3) }

    let(:component_first) { components.first }
    let(:component_last) { components.last }
    let(:expected_value) { { name: component_first.name, version: component_first.version } }

    it 'stores hierachies' do
      components.each { |component| report.add_component(component) }
      report.add_dependency(component_first.ref, component_last.ref)

      report.ensure_ancestors!

      expect(component_last.ancestors).to match_array([expected_value])
    end
  end

  describe '#add_metadata_component' do
    let_it_be(:metadata_component, freeze: false) { create(:ci_reports_sbom_component) }
    let_it_be(:component, freeze: false) { create(:ci_reports_sbom_component) }

    it 'sets empty hash into ancestors' do
      report.set_metadata_component(metadata_component)
      report.add_component(component)
      report.add_dependency(metadata_component.ref, component.ref)

      report.ensure_ancestors!

      expect(component.ancestors).to match_array([{}])
    end
  end

  describe '#image?' do
    let(:report) do
      described_class.new(third_party_sbom_support: third_party_sbom_support).tap do |report|
        report.metadata.component_type = component_type
        report.metadata.properties = properties
      end
    end

    let(:third_party_sbom_support) { true }
    let(:component_type) { 'container' }
    let(:properties) { [] }

    subject { report.image? }

    it { is_expected.to be(true) }

    context 'when the subject has another type' do
      let(:component_type) { 'application' }

      it { is_expected.to be(false) }
    end

    context 'when the SBOM records no subject' do
      let(:component_type) { nil }

      it { is_expected.to be(false) }
    end

    context 'when the SBOM records a GitLab property' do
      let(:properties) { [{ 'name' => 'gitlab:container_scanning:image:name', 'value' => 'alpine' }] }

      it { is_expected.to be(false) }
    end

    context 'when the report has no third-party SBOM support' do
      let(:third_party_sbom_support) { false }

      it { is_expected.to be(false) }
    end
  end

  describe '#split_by_path' do
    let(:first_component) { build(:ci_reports_sbom_component, name: 'first', path: 'core/pom.xml') }
    let(:second_component) { build(:ci_reports_sbom_component, name: 'second', path: 'foo/pom.xml') }
    let(:third_component) { build(:ci_reports_sbom_component, name: 'third', path: 'core/pom.xml') }
    let(:components) { [first_component, second_component, third_component] }

    let(:report) do
      built = build(:ci_reports_sbom_report, source: nil, components: components)
      built.add_dependency(first_component.ref, second_component.ref)
      built
    end

    subject(:split_reports) { report.split_by_path }

    context 'when the components carry no path' do
      let(:components) { build_list(:ci_reports_sbom_component, 2) }

      it 'returns the report itself' do
        expect(split_reports).to contain_exactly(equal(report))
      end
    end

    context 'when the report has no components' do
      let(:components) { [] }

      it 'returns the report itself' do
        expect(split_reports).to contain_exactly(equal(report))
      end
    end

    context 'when the components carry a path' do
      it 'returns one report for each path with the components of that path' do
        expect(split_reports.map { |split| [split.source.input_file_path, split.components.map(&:name)] })
          .to contain_exactly(['core/pom.xml', %w[first third]], ['foo/pom.xml', %w[second]])
      end

      it 'does not return the report itself' do
        expect(split_reports).not_to include(report)
      end

      it 'returns each component once' do
        expect(split_reports.flat_map(&:components)).to match_array(components)
      end

      it 'gives each report a dependency scanning source without a package manager' do
        expect(split_reports.map(&:source)).to all(have_attributes(source_type: :dependency_scanning, packager: nil))
      end

      it 'shares the dependency graph of the report' do
        second_report = split_reports.find { |split| split.components.include?(second_component) }
        second_report.ensure_ancestors!

        expect(second_component.ancestors).to contain_exactly({ name: 'first', version: first_component.version })
      end

      it 'gives each report the metadata and the attributes of the report' do
        expect(split_reports)
          .to all(have_attributes(metadata: report.metadata, sbom_attributes: report.sbom_attributes))
      end

      it 'leaves the report as it is' do
        expect { split_reports }.not_to change { [report.components.dup, report.source, report.errors.dup] }
      end

      context 'when the report has third-party SBOM support' do
        let(:report) do
          described_class.new(third_party_sbom_support: true).tap do |report|
            components.each { |component| report.add_component(component) }
          end
        end

        it 'gives each report the third-party SBOM support of the report' do
          expect(split_reports.map(&:third_party_sbom_support)).to contain_exactly(true, true)
        end
      end

      describe 'the record of the path as a file of the repository' do
        let(:gitlab_property) { { 'name' => 'gitlab:dependency_scanning:input_file:path', 'value' => 'pom.xml' } }
        let(:component_type) { 'container' }
        let(:properties) { [] }

        let(:report) do
          described_class.new(third_party_sbom_support: third_party_sbom_support).tap do |report|
            report.metadata.component_type = component_type
            report.metadata.properties = properties
            components.each { |component| report.add_component(component) }
          end
        end

        let(:input_files) { split_reports.map { |split| split.source.data['input_file'] } }

        context 'when the SBOM of another generator records an image as its subject' do
          let(:third_party_sbom_support) { true }

          it 'records each path as not in the repository' do
            expect(input_files).to contain_exactly(
              { 'path' => 'core/pom.xml', 'in_repository' => false },
              { 'path' => 'foo/pom.xml', 'in_repository' => false })
          end
        end

        context 'when the SBOM of another generator records another type as its subject' do
          let(:third_party_sbom_support) { true }
          let(:component_type) { 'application' }

          it 'records each path without a mark' do
            expect(input_files).to contain_exactly({ 'path' => 'core/pom.xml' }, { 'path' => 'foo/pom.xml' })
          end
        end

        context 'when the SBOM of another generator records no subject' do
          let(:third_party_sbom_support) { true }
          let(:component_type) { nil }

          it 'records each path without a mark' do
            expect(input_files).to contain_exactly({ 'path' => 'core/pom.xml' }, { 'path' => 'foo/pom.xml' })
          end
        end

        context 'when the SBOM records an image and a GitLab property' do
          let(:third_party_sbom_support) { true }
          let(:properties) { [gitlab_property] }

          it 'records each path without a mark' do
            expect(input_files).to contain_exactly({ 'path' => 'core/pom.xml' }, { 'path' => 'foo/pom.xml' })
          end
        end

        context 'when the report has no third-party SBOM support' do
          let(:third_party_sbom_support) { false }

          it 'records each path without a mark' do
            expect(input_files).to contain_exactly({ 'path' => 'core/pom.xml' }, { 'path' => 'foo/pom.xml' })
          end
        end

        context 'when the components of the image carry a path and some carry none' do
          let(:third_party_sbom_support) { true }
          let(:components) { [first_component, build(:ci_reports_sbom_component, name: 'bare', path: nil)] }

          it 'marks the report of the path and leaves the report of the components without a path as it is' do
            expect(split_reports.map { |split| split.source&.data }).to contain_exactly(
              { 'input_file' => { 'path' => 'core/pom.xml', 'in_repository' => false } }, nil)
          end
        end
      end

      context 'when the report has an error' do
        let(:report) { build(:ci_reports_sbom_report, :invalid, source: nil, components: components) }

        it 'gives each report the error without sharing the list of errors', :aggregate_failures do
          expect(split_reports).to all(have_attributes(errors: report.errors))
          expect(split_reports.map(&:errors)).not_to include(equal(report.errors))
        end
      end

      context 'when a package is listed at two paths' do
        let(:second_again) do
          build(:ci_reports_sbom_component, name: 'second', ref: second_component.ref, path: 'core/pom.xml')
        end

        let(:components) { [first_component, second_component, third_component, second_again] }

        it 'gives the package the same ancestors at each path' do
          split_reports.each(&:ensure_ancestors!)
          ancestors = split_reports.flat_map do |split|
            split.components.select { |component| component.ref == second_component.ref }.map(&:ancestors)
          end

          expected_ancestors = [{ name: 'first', version: first_component.version }]

          expect(ancestors).to contain_exactly(expected_ancestors, expected_ancestors)
        end
      end
    end

    context 'when only some of the components carry a path' do
      let(:no_path_component) { build(:ci_reports_sbom_component, name: 'no-path') }
      let(:components) { [first_component, no_path_component, third_component] }

      it 'returns the components without a path in a report with the source of the report' do
        expect(split_reports.map { |split| [split.source&.input_file_path, split.components.map(&:name)] })
          .to contain_exactly(['core/pom.xml', %w[first third]], [nil, %w[no-path]])
      end

      it 'returns each component once' do
        expect(split_reports.flat_map(&:components)).to match_array(components)
      end

      context 'when the report has a source' do
        let(:report) { build(:ci_reports_sbom_report, components: components) }

        it 'gives the report of the components without a path that source' do
          expect(split_reports.last.source).to equal(report.source)
        end
      end

      context 'when a component without a path is listed first' do
        let(:components) { [no_path_component, second_component] }

        it 'returns the report of the components without a path last' do
          expect(split_reports.map { |split| split.components.map(&:name) }).to eq([%w[second], %w[no-path]])
        end
      end
    end
  end

  describe '#split_by_path with vulnerability entries' do
    let_it_be(:fixtures) { Rails.root.join('ee/spec/fixtures/sbom/third_party') }

    let(:entry_class) { Gitlab::Ci::Reports::Sbom::VulnerabilityEntry }
    let(:report) { described_class.new(third_party_sbom_support: true) }
    let(:split_reports) { report.split_by_path }
    let(:ids_by_path) do
      split_reports.to_h do |split|
        [split.source.input_file_path, split.vulnerabilities&.map { |entry| entry.data['id'] }&.sort]
      end
    end

    context 'with a Trivy SBOM of a Maven project with a parent pom.xml' do
      let(:blob) { ActiveSupport::Gzip.decompress(File.binread(fixtures.join('trivy_vulnerabilities.cdx.json.gz'))) }

      before do
        Gitlab::Ci::Parsers::Sbom::Cyclonedx.new.parse!(blob, report)
      end

      it 'keeps each entry on the reports of the paths of the components it affects' do
        expect(ids_by_path).to eq(
          'bar/pom.xml' => %w[CVE-2015-6420 CVE-2015-7501],
          'core/pom.xml' => %w[CVE-2025-48924],
          'foo/pom.xml' => %w[CVE-2025-48924 CVE-2025-49128 CVE-2026-54514],
          'pom.xml' => %w[CVE-2025-48924 CVE-2025-49128 CVE-2026-54514]
        )
      end

      it 'gives each entry the references of the components of its report that it affects' do
        refs_by_path = split_reports.to_h do |split|
          entry = split.vulnerabilities.find { |vulnerability| vulnerability.data['id'] == 'CVE-2025-48924' }
          [split.source.input_file_path, entry&.refs]
        end

        expect(refs_by_path).to eq(
          'bar/pom.xml' => nil,
          'core/pom.xml' => %w[8e0fedaf-8430-49fa-90ce-cc924daa0177],
          'foo/pom.xml' => %w[c958c10d-9c22-43e0-be15-0b83f0c975cf],
          'pom.xml' => %w[879a87f5-a98b-4b09-b281-8cd8c41b4ace dcf08849-f1cf-4283-a074-0ccc0eb7d66c]
        )
      end

      it 'keeps the entries as recorded' do
        kept = split_reports.flat_map(&:vulnerabilities).map(&:data)

        expect(Gitlab::Json::SafeParser.parse(blob)['vulnerabilities']).to include(*kept)
      end
    end

    context 'with components built in memory' do
      let(:commons_io_at_core) do
        build(:ci_reports_sbom_component, ref: 'commons-io', name: 'commons-io', path: 'core/package.json')
      end

      let(:commons_io_at_foo) do
        build(:ci_reports_sbom_component, ref: 'commons-io', name: 'commons-io', path: 'foo/package.json')
      end

      let(:lodash_at_foo) { build(:ci_reports_sbom_component, ref: 'lodash', name: 'lodash', path: 'foo/package.json') }
      let(:lodash_without_path) { build(:ci_reports_sbom_component, ref: 'lodash', name: 'lodash', path: nil) }
      let(:components) { [commons_io_at_core, commons_io_at_foo, lodash_at_foo] }
      let(:entries) { nil }

      before do
        components.each { |component| report.add_component(component) }
        report.vulnerabilities = entries
      end

      context 'when the SBOM records no vulnerabilities array' do
        it 'gives each report no entries' do
          expect(split_reports.map(&:vulnerabilities)).to match_array([nil, nil])
        end
      end

      context 'when the vulnerabilities array is empty' do
        let(:entries) { [] }

        it 'gives each report an empty list' do
          expect(split_reports.map(&:vulnerabilities)).to match_array([[], []])
        end
      end

      context 'when an entry affects a package that is listed at two paths' do
        let(:entries) do
          [entry_class.from_sbom({ 'id' => 'CVE-2021-29425', 'affects' => [{ 'ref' => 'commons-io' }] })]
        end

        it 'keeps the entry on the report of each path' do
          expect(ids_by_path).to eq(
            'core/package.json' => %w[CVE-2021-29425],
            'foo/package.json' => %w[CVE-2021-29425]
          )
        end
      end

      context 'when an entry affects packages at two paths' do
        let(:entries) do
          [entry_class.from_sbom({
            'id' => 'CVE-2021-29425', 'affects' => [{ 'ref' => 'commons-io' }, { 'ref' => 'lodash' }]
          })]
        end

        it 'keeps on each report only the references of its own components' do
          refs_by_path = split_reports.to_h do |split|
            [split.source.input_file_path, split.vulnerabilities.map(&:refs)]
          end

          expect(refs_by_path).to eq(
            'core/package.json' => [%w[commons-io]],
            'foo/package.json' => [%w[commons-io lodash]]
          )
        end
      end

      context 'when several entries affect components at several paths' do
        let(:entries) do
          [
            entry_class.from_sbom({
              'id' => 'CVE-2021-0001', 'affects' => [{ 'ref' => 'lodash' }, { 'ref' => 'commons-io' }]
            }),
            entry_class.from_sbom({ 'id' => 'CVE-2021-0002', 'affects' => [{ 'ref' => 'commons-io' }] }),
            entry_class.from_sbom({
              'id' => 'CVE-2021-0003', 'affects' => [{ 'ref' => 'lodash' }, { 'ref' => 'commons-text' }]
            })
          ]
        end

        it 'gives each path its entries in the order of the SBOM, with the references in the order of the entry' do
          entries_by_path = split_reports.to_h do |split|
            [split.source.input_file_path, split.vulnerabilities.map { |entry| [entry.data['id'], entry.refs] }]
          end

          expect(entries_by_path).to eq(
            'core/package.json' => [
              ['CVE-2021-0001', %w[commons-io]], ['CVE-2021-0002', %w[commons-io]]
            ],
            'foo/package.json' => [
              ['CVE-2021-0001', %w[lodash commons-io]], ['CVE-2021-0002', %w[commons-io]],
              ['CVE-2021-0003', %w[lodash]]
            ]
          )
        end
      end

      context 'when an entry affects no component of the SBOM' do
        let(:entries) do
          [entry_class.from_sbom({ 'id' => 'CVE-2022-42889', 'affects' => [{ 'ref' => 'commons-text' }] })]
        end

        it 'keeps the entry on no report' do
          expect(split_reports.map(&:vulnerabilities)).to match_array([[], []])
        end
      end

      context 'when an entry records no affects' do
        let(:entries) { [entry_class.from_sbom({ 'id' => 'CVE-2022-42889' })] }

        it 'keeps the entry on no report' do
          expect(split_reports.map(&:vulnerabilities)).to match_array([[], []])
        end
      end

      context 'when an entry records no id' do
        let(:entries) { [entry_class.from_sbom({ 'affects' => [{ 'ref' => 'lodash' }] })] }

        it 'keeps the entry on the report of the component it affects' do
          expect(split_reports.map { |split| split.vulnerabilities.map(&:data) })
            .to match_array([[], [{ 'affects' => [{ 'ref' => 'lodash' }] }]])
        end
      end

      context 'when the components mix paths and no path' do
        let(:components) { [commons_io_at_core, lodash_without_path] }
        let(:entries) do
          [entry_class.from_sbom({
            'id' => 'CVE-2021-29425', 'affects' => [{ 'ref' => 'commons-io' }, { 'ref' => 'lodash' }]
          })]
        end

        it 'keeps the entry on the report of the path and on the report of the components without a path' do
          refs_by_path = split_reports.to_h do |split|
            [split.source&.input_file_path, split.vulnerabilities.map(&:refs)]
          end

          expect(refs_by_path).to eq('core/package.json' => [%w[commons-io]], nil => [%w[lodash]])
        end
      end

      context 'when no component has a path' do
        let(:components) { [lodash_without_path] }
        let(:entries) { [entry_class.from_sbom({ 'id' => 'CVE-2021-29425', 'affects' => [{ 'ref' => 'lodash' }] })] }

        it 'returns the report with its entries as they are' do
          expect(split_reports).to contain_exactly(equal(report))
          expect(report.vulnerabilities).to eq(entries)
        end
      end

      context 'when the report is copied' do
        let(:entries) { [entry_class.from_sbom({ 'id' => 'CVE-2021-29425', 'affects' => [{ 'ref' => 'lodash' }] })] }

        it 'keeps the entries in the copy' do
          expect(report.dup).to have_attributes(vulnerabilities: entries)
        end
      end
    end
  end
end
