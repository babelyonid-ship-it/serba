# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::Ingestion::Tasks::IngestIdentifiers, feature_category: :vulnerability_management do
  using RSpec::Parameterized::TableSyntax

  describe '#execute' do
    let_it_be(:pipeline) { create(:ci_pipeline) }

    let(:existing_fingerprint) { Digest::SHA1.hexdigest('type:id') }
    let(:vulnerability_identifier) { create(:vulnerabilities_identifier, project: pipeline.project, fingerprint: existing_fingerprint, name: 'bar') }
    let(:existing_report_identifier) { create(:ci_reports_security_identifier, external_id: 'id', external_type: 'type') }
    let(:extra_identifiers) { Array.new(21) { |index| create(:ci_reports_security_identifier, external_id: "id-#{index}", external_type: 'type') } }
    let(:identifiers) { extra_identifiers.unshift(existing_report_identifier) }
    let(:expected_fingerprints) { Array.new(19) { |index| Digest::SHA1.hexdigest("type:id-#{index}") }.unshift(existing_fingerprint).sort }

    let(:report_finding) { create(:ci_reports_security_finding, identifiers: identifiers) }
    let(:finding_map) { create(:finding_map, report_finding: report_finding, pipeline: pipeline) }
    let(:service_object) { described_class.new(pipeline, [finding_map]) }
    let(:project_identifiers) { pipeline.project.vulnerability_identifiers }
    let(:unchanged_identifier) do
      create(:vulnerabilities_identifier,
        project: pipeline.project,
        fingerprint: Digest::SHA1.hexdigest('type:id-0'),
        external_type: 'type',
        external_id: 'id-0',
        name: 'type-id-0',
        url: nil)
    end

    subject(:ingest_identifiers) { service_object.execute }

    it 'creates new records and updates the existing ones' do
      expect { ingest_identifiers }.to change { project_identifiers.count }.from(1).to(20)
                                   .and change { vulnerability_identifier.reload.name }
    end

    it 'sets the identifier_ids for the finding_map object' do
      expect { ingest_identifiers }.to(
        change { project_identifiers.where(id: finding_map.identifier_ids).pluck(:fingerprint).sort }
          .from([])
          .to(expected_fingerprints))
    end

    context 'when an identifier already exists unchanged' do
      before do
        unchanged_identifier.update!(updated_at: 1.week.ago)
      end

      it 'does not rewrite it' do
        was = unchanged_identifier.reload.updated_at

        ingest_identifiers

        expect(unchanged_identifier.reload.updated_at).to eq(was)
      end

      it 'still resolves its id onto the finding map' do
        ingest_identifiers

        expect(finding_map.identifier_ids).to include(unchanged_identifier.id)
      end
    end

    it 'upserts the identifiers in controlled batches' do
      expect(described_class.klass).to receive(:bulk_upsert!)
        .with(anything, hash_including(batch_size: 50))
        .and_call_original

      ingest_identifiers
    end

    context 'when the identifiers span multiple insert batches' do
      before do
        vulnerability_identifier
        allow(described_class).to receive(:batch_size).and_return(3)
      end

      it 'creates all records and sets the identifier_ids for the finding_map object' do
        expect { ingest_identifiers }.to change { project_identifiers.count }.from(1).to(20)
          .and change { project_identifiers.where(id: finding_map.identifier_ids).pluck(:fingerprint).sort }
            .from([])
            .to(expected_fingerprints)
      end
    end

    context 'with multiple projects' do
      let_it_be(:other_pipeline) { create(:ci_pipeline) }

      let(:identifiers) { Array.new(10) { |index| create(:ci_reports_security_identifier, external_id: "id-#{index}", external_type: 'type') } }
      let(:other_finding_map) { create(:finding_map, report_finding: report_finding, pipeline: other_pipeline) }
      let(:service_object) { described_class.new(nil, [finding_map, other_finding_map]) }
      let(:other_project_identifiers) { other_pipeline.project.vulnerability_identifiers }

      it 'creates records for multiple projects' do
        expect { ingest_identifiers }.to change { project_identifiers.count }.from(0).to(10)
          .and change { other_project_identifiers.count }.from(0).to(10)
      end
    end

    context 'when two projects hold the same fingerprint' do
      let_it_be(:other_pipeline) { create(:ci_pipeline) }

      let(:shared_fingerprint) { Digest::SHA1.hexdigest('type:id-0') }
      let(:identifiers) { [create(:ci_reports_security_identifier, external_id: 'id-0', external_type: 'type')] }
      let(:other_finding_map) { create(:finding_map, report_finding: report_finding, pipeline: other_pipeline) }
      let(:service_object) { described_class.new(pipeline, [finding_map, other_finding_map]) }

      let(:changed_in_other_project) do
        create(:vulnerabilities_identifier,
          project: other_pipeline.project,
          fingerprint: shared_fingerprint,
          external_type: 'type',
          external_id: 'id-0',
          name: 'stale name',
          url: nil)
      end

      before do
        unchanged_identifier.update!(updated_at: 1.week.ago)
        changed_in_other_project.update!(updated_at: 1.week.ago)
      end

      # A lookup that did not group by project would compare each row against the other
      # project's attributes, so the unchanged row would look changed and get rewritten.
      it 'compares each project against its own row' do
        was = unchanged_identifier.reload.updated_at

        ingest_identifiers

        expect(unchanged_identifier.reload.updated_at).to eq(was)
        expect(changed_in_other_project.reload.name).to eq('type-id-0')
      end

      it 'resolves each project id onto its own finding map' do
        ingest_identifiers

        expect(finding_map.identifier_ids).to eq([unchanged_identifier.id])
        expect(other_finding_map.identifier_ids).to eq([changed_in_other_project.id])
      end
    end

    context 'with findings of third-party SBOMs' do
      let(:gitlab_url) { 'https://nvd.nist.gov/vuln/detail/CVE-2025-49128' }
      let(:scanner) do
        Gitlab::VulnerabilityScanning::ThirdParty::Scanner.new(
          external_id: 'cyclonedx-trivy', name: 'trivy', vendor: nil, version: nil
        )
      end

      let(:gitlab_identifier) do
        build(:ci_reports_security_identifier, external_type: 'cve', external_id: 'CVE-2025-49128',
          name: 'CVE-2025-49128', url: gitlab_url)
      end

      let(:gitlab_map) do
        create(:finding_map, report_finding: build(:ci_reports_security_finding, identifiers: [gitlab_identifier]),
          pipeline: pipeline)
      end

      let(:sbom_map) do
        identifier = build(:ci_reports_security_identifier, external_type: 'cve', external_id: 'CVE-2025-49128',
          name: 'CVE-2025-49128', url: sbom_url)

        finding = build(:ci_reports_security_finding, scanner: scanner, identifiers: [identifier])

        create(:finding_map, report_finding: finding, pipeline: pipeline)
      end

      let(:row) { project_identifiers.find_by(external_id: 'CVE-2025-49128') }
      let(:ingest) { ->(*finding_maps) { described_class.new(pipeline, finding_maps).execute } }

      where(:sbom_url) { [[nil], ['https://osv.dev/vulnerability/CVE-2025-49128']] }

      with_them do
        it "does not rewrite the row that GitLab's finding gave the identifier" do
          ingest.call(gitlab_map)
          row.update!(updated_at: 1.week.ago)

          expect { ingest.call(sbom_map) }.not_to change { row.reload.attributes }
          expect(sbom_map.identifier_ids).to eq([row.id])
        end

        it "gives the identifier the values of GitLab's finding when the SBOM finding comes first" do
          ingest.call(sbom_map)
          expect(row.url).to eq(sbom_url)

          ingest.call(gitlab_map)
          expect(row.reload).to have_attributes(name: 'CVE-2025-49128', url: gitlab_url)
        end

        it 'creates the row of an identifier that only the SBOM finding carries' do
          expect { ingest.call(sbom_map) }.to change { project_identifiers.count }.by(1)
          expect(row).to have_attributes(name: 'CVE-2025-49128', url: sbom_url)
        end

        context 'when the scanner is not the one of a third-party SBOM' do
          let(:scanner) { build(:ci_reports_security_scanner, external_id: 'cyclonedx-trivy') }

          it 'rewrites the row as for any other report' do
            ingest.call(gitlab_map)

            expect { ingest.call(sbom_map) }.to change { row.reload.url }.from(gitlab_url).to(sbom_url)
          end
        end

        context 'when the finding has no scanner' do
          let(:scanner) { nil }

          it 'rewrites the row as for any other report' do
            ingest.call(gitlab_map)

            expect { ingest.call(sbom_map) }.to change { row.reload.url }.from(gitlab_url).to(sbom_url)
          end
        end
      end

      context 'when the slice has several findings that each carry several identifiers' do
        let(:finding_maps) do
          Array.new(2) do |index|
            identifiers = Array.new(2) do |position|
              build(:ci_reports_security_identifier, external_type: 'cve', external_id: "CVE-2025-#{index}-#{position}",
                name: "CVE-2025-#{index}-#{position}", url: nil)
            end

            finding = build(:ci_reports_security_finding, scanner: scanner, identifiers: identifiers)
            create(:finding_map, report_finding: finding, pipeline: pipeline)
          end
        end

        before do
          ingest.call(*finding_maps)
          project_identifiers.update_all(name: 'old name', updated_at: 1.week.ago)
        end

        it 'keeps the rows of the identifiers that the third-party findings carry' do
          ingest.call(*finding_maps)

          expect(project_identifiers.pluck(:name).uniq).to eq(['old name'])
          expect(finding_maps.flat_map(&:identifier_ids)).to match_array(project_identifiers.ids)
        end

        context 'when the findings are not those of third-party SBOMs' do
          let(:scanner) { nil }

          it 'rewrites the rows of the identifiers that the findings carry' do
            ingest.call(*finding_maps)

            expect(project_identifiers.where(name: 'old name')).to be_empty
            expect(finding_maps.flat_map(&:identifier_ids)).to match_array(project_identifiers.ids)
          end
        end
      end

      context 'when the slice holds a finding of GitLab and a finding of a third-party SBOM' do
        let(:other_sbom_map) do
          identifier = build(:ci_reports_security_identifier, external_type: 'cve', external_id: 'CVE-2025-1',
            name: 'CVE-2025-1', url: nil)
          finding = build(:ci_reports_security_finding, scanner: scanner, identifiers: [identifier])

          create(:finding_map, report_finding: finding, pipeline: pipeline)
        end

        before do
          ingest.call(gitlab_map)
          row.update!(name: 'old name', url: nil, updated_at: 1.week.ago)
        end

        it "keeps rewriting the row that GitLab's finding gave the identifier" do
          ingest.call(gitlab_map, other_sbom_map)

          expect(row.reload).to have_attributes(name: 'CVE-2025-49128', url: gitlab_url)
        end

        it 'creates the row of the identifier that only the third-party finding carries' do
          expect { ingest.call(gitlab_map, other_sbom_map) }.to change { project_identifiers.count }.by(1)
          expect(other_sbom_map.identifier_ids).to eq([project_identifiers.find_by!(external_id: 'CVE-2025-1').id])
        end
      end

      context 'when third-party SBOM support is enabled for the project of the slice only' do
        let(:sbom_url) { 'https://osv.dev/vulnerability/CVE-2025-49128' }

        before do
          stub_feature_flags(third_party_sbom_support: pipeline.project)
        end

        it "does not rewrite the row that GitLab's finding gave the identifier" do
          ingest.call(gitlab_map)
          row.update!(updated_at: 1.week.ago)

          expect { ingest.call(sbom_map) }.not_to change { row.reload.attributes }
        end
      end

      context 'when third-party SBOM support is enabled for another project only' do
        let(:sbom_url) { 'https://osv.dev/vulnerability/CVE-2025-49128' }

        before do
          stub_feature_flags(third_party_sbom_support: build_stubbed(:project))
        end

        it 'rewrites the row that the finding of GitLab gave the identifier, as for any other report' do
          ingest.call(gitlab_map)

          expect { ingest.call(sbom_map) }.to change { row.reload.url }.from(gitlab_url).to(sbom_url)
        end
      end

      context 'when third-party SBOM support is disabled for the project' do
        let(:sbom_url) { 'https://osv.dev/vulnerability/CVE-2025-49128' }

        before do
          stub_feature_flags(third_party_sbom_support: false)
        end

        it 'rewrites the row that the finding of GitLab gave the identifier, as for any other report' do
          ingest.call(gitlab_map)

          expect { ingest.call(sbom_map) }.to change { row.reload.url }.from(gitlab_url).to(sbom_url)
        end
      end

      context 'when the slice has no pipeline' do
        let(:sbom_url) { 'https://osv.dev/vulnerability/CVE-2025-49128' }

        it 'ingests the identifiers of the findings like those of any other report' do
          expect { described_class.new(nil, [gitlab_map]).execute }.to change { project_identifiers.count }.by(1)
          expect(row).to have_attributes(url: gitlab_url)
        end

        it 'rewrites the row that the finding of GitLab gave the identifier, as for any other report' do
          ingest.call(gitlab_map)

          expect { described_class.new(nil, [sbom_map]).execute }.to change { row.reload.url }
            .from(gitlab_url).to(sbom_url)
        end
      end

      context 'when two scanners of third-party SBOMs give an identifier different names and urls' do
        let(:osv_scanner) do
          Gitlab::VulnerabilityScanning::ThirdParty::Scanner.new(
            external_id: 'cyclonedx-osv', name: 'osv', vendor: nil, version: nil
          )
        end

        let(:gitlab_identifier) do
          build(:ci_reports_security_identifier, external_type: 'cve', external_id: 'CVE-2025-49128',
            name: 'CVE-2025-49128 (NVD)', url: gitlab_url)
        end

        let(:trivy_map) do
          identifier = build(:ci_reports_security_identifier, external_type: 'cve', external_id: 'CVE-2025-49128',
            name: 'CVE-2025-49128', url: nil)
          finding = build(:ci_reports_security_finding, scanner: scanner, identifiers: [identifier])
          create(:finding_map, report_finding: finding, pipeline: pipeline)
        end

        let(:osv_map) do
          identifier = build(:ci_reports_security_identifier, external_type: 'cve', external_id: 'CVE-2025-49128',
            name: 'GHSA entry for CVE-2025-49128', url: 'https://osv.dev/vulnerability/CVE-2025-49128')
          finding = build(:ci_reports_security_finding, scanner: osv_scanner, identifiers: [identifier])
          create(:finding_map, report_finding: finding, pipeline: pipeline)
        end

        it "leaves the name and url of GitLab's finding in the row" do
          ingest.call(gitlab_map)
          ingest.call(trivy_map)
          ingest.call(osv_map)

          expect(row).to have_attributes(name: 'CVE-2025-49128 (NVD)', url: gitlab_url)
        end

        it 'keeps the values that the first scan wrote when a later scan of another scanner disagrees' do
          ingest.call(trivy_map)
          ingest.call(osv_map)

          expect(row).to have_attributes(name: 'CVE-2025-49128', url: nil)
          expect([trivy_map.identifier_ids, osv_map.identifier_ids]).to match_array([[row.id], [row.id]])
        end

        it 'keeps the values that the first scan wrote whichever scanner it is' do
          ingest.call(osv_map)
          ingest.call(trivy_map)

          expect(row).to have_attributes(name: 'GHSA entry for CVE-2025-49128',
            url: 'https://osv.dev/vulnerability/CVE-2025-49128')
        end

        it 'takes the values of the first finding when one slice holds both findings' do
          ingest.call(osv_map, trivy_map)

          expect(row).to have_attributes(name: 'GHSA entry for CVE-2025-49128',
            url: 'https://osv.dev/vulnerability/CVE-2025-49128')
        end
      end
    end

    it_behaves_like 'bulk insertable task'
  end
end
