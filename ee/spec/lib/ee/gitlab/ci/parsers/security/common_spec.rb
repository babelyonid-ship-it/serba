# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Ci::Parsers::Security::Common, feature_category: :vulnerability_management do
  describe '#parse!' do
    where(signatures_enabled: [true, false])
    with_them do
      let_it_be(:pipeline) { create(:ci_pipeline) }

      let(:artifact) { build(:ci_job_artifact, :common_security_report) }
      let(:report) { Gitlab::Ci::Reports::Security::Report.new(artifact.file_type, pipeline, 2.weeks.ago) }
      let(:location) { ::Gitlab::Ci::Reports::Security::Locations::DependencyScanning.new(file_path: 'yarn/yarn.lock', package_version: 'v2', package_name: 'saml2') }
      let(:tracking_data) { nil }

      before do
        allow_next_instance_of(described_class) do |parser|
          allow(parser).to receive_messages(create_location: location, tracking_data: tracking_data)
        end

        artifact.each_blob { |blob| described_class.parse!(blob, report, signatures_enabled: signatures_enabled) }
      end

      describe 'schema validation' do
        let(:validator_class) { Gitlab::SecurityReportSchemas::Validator }
        let(:parser) { described_class.new(+'{}', report, signatures_enabled: signatures_enabled, validate: validate) }

        subject(:parse_report) { parser.parse! }

        before do
          allow(validator_class).to receive(:new).and_call_original
        end

        context 'when the validate flag is set as `true`' do
          let(:validate) { true }
          let(:valid?) { false }

          before do
            allow_next_instance_of(validator_class) do |instance|
              allow(instance).to receive_messages(valid?: valid?, errors: ['foo'])
            end

            allow(parser).to receive_messages(create_scanner: true, create_scan: true, collate_remediations: [])
          end

          context 'when the report data is not valid according to the schema' do
            it 'does not try to create report entities' do
              parse_report

              expect(parser).not_to have_received(:create_scanner)
              expect(parser).not_to have_received(:create_scan)
              expect(parser).not_to have_received(:collate_remediations)
            end
          end

          context 'when the report data is valid according to the schema' do
            let(:valid?) { true }

            it 'keeps the execution flow as normal' do
              parse_report

              expect(parser).to have_received(:create_scanner)
              expect(parser).to have_received(:create_scan)
              expect(parser).to have_received(:collate_remediations)
            end
          end
        end
      end

      describe 'parsing remediations' do
        let(:expected_remediation) { create(:ci_reports_security_remediation, diff: 'dG90YWxseSBsZWdpdGltYXRlIGRpZmYsIDEwLzEwIHdvdWxkIGFwcGx5') }

        context 'when one remediation closes two CVEs' do
          it 'assigns it to both findings', :aggregate_failures do
            vulnerability1 = report.findings[2]
            vulnerability2 = report.findings[3]

            remediation = {
              'summary' => 'this remediates the third and fourth vulnerability',
              'diff' => 'dG90YWxseSBsZWdpdGltYXRlIGRpZmYsIDEwLzEwIHdvdWxkIGFwcGx5',
              __oj_introspection: {
                start_byte: 12376,
                end_byte: 12661
              }
            }.deep_stringify_keys

            [vulnerability1, vulnerability2].each do |vulnerability|
              stored_remediation = Gitlab::Json.parse(vulnerability.raw_metadata)['remediations'].first

              expect(stored_remediation).to include remediation
              expect(stored_remediation).not_to have_key('fixes')
              expect(vulnerability.remediations.first.byte_offsets).to eq(start_byte: 12376, end_byte: 12661)
            end
          end
        end

        it 'finds remediation with same id', :aggregate_failures do
          finding = report.findings[5]

          remediation = {
            'summary' => 'this fixed CVE',
            'diff' => 'dG90YWxseSBsZWdpdGltYXRlIGRpZmYsIDEwLzEwIHdvdWxkIGFwcGx5',
            __oj_introspection: {
              start_byte: 13090,
              end_byte: 13284
            }
          }.deep_stringify_keys
          stored_remediation = Gitlab::Json.parse(finding.raw_metadata)['remediations'].first

          expect(stored_remediation).to include remediation
          expect(stored_remediation).not_to have_key('fixes')
          expect(finding.remediations.first.checksum).to eq(expected_remediation.checksum)
        end

        it 'does not assign any remediation to the finding if there exists no related remediation' do
          finding = report.findings[6]

          expect(Gitlab::Json.parse(finding.raw_metadata)['remediations'].first).to be_nil
          expect(finding.remediations).to match([])
        end

        context 'when a remediation fix has no id' do
          it 'does not assign the remediation to a finding without an id', :aggregate_failures do
            report_data = Gitlab::Json.parse(fixture_file('security_reports/master/gl-common-scanning-report.json'))
            report_data['vulnerabilities'].last.delete('id')
            report_data['remediations'] << { 'fixes' => [{}], 'summary' => 'fix without id', 'diff' => 'ZGlmZg==' }
            report_without_ids = Gitlab::Ci::Reports::Security::Report.new(artifact.file_type, pipeline, 2.weeks.ago)

            described_class.parse!(Gitlab::Json.dump(report_data), report_without_ids, signatures_enabled: signatures_enabled)
            finding = report_without_ids.findings.last

            expect(Gitlab::Json.parse(finding.raw_metadata)).not_to have_key('id')
            expect(finding.remediations).to be_empty
          end
        end
      end

      describe 'parsing scan' do
        it 'returns scan object for each finding' do
          scans = report.findings.map(&:scan)

          expect(scans.map(&:status).all?('success')).to be(true)
          expect(scans.map(&:type).all?('dependency_scanning')).to be(true)
          expect(scans.map(&:start_time).all?('2022-08-10T21:37:00')).to be(true)
          expect(scans.map(&:end_time).all?('2022-08-10T21:38:00')).to be(true)
          expect(scans.size).to eq(7)
          expect(scans.first).to be_a(::Gitlab::Ci::Reports::Security::Scan)
        end
      end
    end
  end
end
