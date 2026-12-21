# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::StoreScansService, 'with third-party SBOMs', feature_category: :software_composition_analysis do
  using RSpec::Parameterized::TableSyntax

  let_it_be(:project) { create(:project, :small_repo) }
  let_it_be(:pipeline) do
    create(:ee_ci_pipeline, :success, project: project, user: create(:user), ref: project.default_branch,
      sha: project.commit.id)
  end

  let(:enabled) { true }
  let(:sbom_fixtures) { %w[trivy_vulnerabilities] }
  let(:artifacts) do
    sbom_fixtures.map do |name|
      create(:ee_ci_job_artifact, file_type: :cyclonedx, file_format: :gzip,
        job: create(:ee_ci_build, :success, pipeline: pipeline, project: project),
        file: fixture_file_upload("ee/spec/fixtures/sbom/third_party/#{name}.cdx.json.gz", 'application/x-gzip'))
    end
  end

  let(:vulnerability_findings) do
    Vulnerabilities::Finding.where(project_id: project.id).includes(:scanner, :primary_identifier).map do |finding|
      [finding.scanner.external_id, finding.primary_identifier.external_id, finding.location['file'], finding.severity]
    end
  end

  let(:gitlab_finding) do
    [Gitlab::VulnerabilityScanning::SecurityScanner::EXTERNAL_ID, '9a1b7d7e-6b55-4d8e-9e3f-4f8a3f0c1e21',
      'bar/pom.xml', 'medium']
  end

  before_all do
    create(:pm_affected_package,
      advisory: create(:pm_advisory, advisory_xid: '9a1b7d7e-6b55-4d8e-9e3f-4f8a3f0c1e21', source_xid: 'glad',
        identifiers: [create(:pm_identifier, type: 'cve', name: 'CVE-2015-7501', value: 'CVE-2015-7501',
          url: 'https://nvd.example.test/CVE-2015-7501')]),
      purl_type: 'maven', package_name: 'commons-collections/commons-collections', affected_range: '[3.0,3.2.2)',
      fixed_versions: ['3.2.2'])
  end

  before do
    stub_licensed_features(dependency_scanning: true, security_dashboard: true)
    stub_feature_flags(third_party_sbom_support: false) unless enabled
    artifacts
    Security::ProjectTrackedContexts::FindOrCreateService.from_pipeline(pipeline).execute
    described_class.execute(pipeline)
    Security::Ingestion::IngestReportsService.execute(pipeline)
  end

  context 'with a Trivy SBOM' do
    it 'stores one dependency scanning scan with the findings of the entries, severity of the first rating' do
      expect(pipeline.security_scans.map(&:scan_type)).to eq(%w[dependency_scanning])
      expect(vulnerability_findings.size).to eq(9)
      expect(vulnerability_findings.map(&:first).uniq).to eq(%w[cyclonedx-trivy])
      expect(vulnerability_findings).to include(['cyclonedx-trivy', 'CVE-2015-7501', 'bar/pom.xml', 'high'])
    end

    context 'when third-party SBOM support is disabled for the project' do
      let(:enabled) { false }

      it 'stores no scan and no finding' do
        expect(pipeline.security_scans).to be_empty
        expect(vulnerability_findings).to be_empty
      end
    end
  end

  context 'with a Trivy SBOM whose entries have references and texts that cannot be stored, and a GitLab SBOM' do
    let(:sbom_fixtures) { %w[trivy_unusable_entries gitlab_dependency_scanning_maven_bar] }
    let(:trivy_identifiers) do
      vulnerability_findings.select { |finding| finding.first == 'cyclonedx-trivy' }.pluck(1)
    end

    let(:enrichment_cves) { Security::FindingEnrichment.where(project_id: project.id).pluck(:cve) }
    let(:finding_of) do
      ->(external_id) do
        Vulnerabilities::Finding.joins(:primary_identifier)
          .find_by(vulnerability_identifiers: { external_id: external_id })
      end
    end

    it "stores the scan of each job, with GitLab's finding next to those of Trivy", :aggregate_failures do
      expect(pipeline.security_scans.map(&:scan_type)).to eq(%w[dependency_scanning dependency_scanning])
      expect(vulnerability_findings).to include(gitlab_finding)
    end

    it 'keeps the finding of an entry whose reference, text, url or source name cannot be stored, and leaves out ' \
      'only that value', :aggregate_failures do
      expect(trivy_identifiers).to include('CVE-2023-0002')
      expect(trivy_identifiers).to include('CVE-2023-0004')
      expect(trivy_identifiers).to include('CVE-2023-12345678901234567')

      expect(finding_of.call('CVE-2023-0005').vulnerability.cvss)
        .to eq([{ 'vendor' => 'Unknown', 'vector' => 'CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:H/A:H' }])

      expect(finding_of.call('CVE-2023-0006').finding_links.map(&:url))
        .to match_array(%w[https://example.com/advisory-a https://example.com/advisory-b])

      vendors = %w[CVE-2023-0009 CVE-2023-0010].map do |external_id|
        finding_of.call(external_id).vulnerability.cvss.pluck('vendor')
      end

      expect(vendors).to eq([['s' * 255], ['Unknown']])
    end

    it 'makes no finding of an entry whose id has a NUL character, a newline, a tab or 65 characters, and keeps ' \
      'the finding of one with 64', :aggregate_failures do
      expect(trivy_identifiers.grep(/CVE-2023-0003/)).to be_empty
      expect(trivy_identifiers.grep(/CVE-2023-000[78]/)).to be_empty
      expect(trivy_identifiers).to include("CVE-2023-#{'6' * 55}")
      expect(trivy_identifiers).not_to include("CVE-2023-#{'7' * 56}")
    end

    it 'enriches the findings of the CVE ids that the database accepts, up to 24 characters, and no others',
      :aggregate_failures do
      expect(enrichment_cves).to include('CVE-2023-0001', 'CVE-2023-0002', 'CVE-2023-0004')
      expect(enrichment_cves).not_to include('CVE-2023-12345678901234567')
      expect(enrichment_cves).to include('CVE-2023-111111111111111')
      expect(enrichment_cves).not_to include('CVE-2023-2222222222222222')
      expect(trivy_identifiers).to include('CVE-2023-111111111111111', 'CVE-2023-2222222222222222')
    end
  end

  context 'with a Trivy SBOM whose advisory url has a NUL character, and a GitLab SBOM' do
    let(:sbom_fixtures) { %w[trivy_link_url_with_nul gitlab_dependency_scanning_maven_bar] }

    it 'rejects the SBOM of Trivy through its schema and still stores the scan and finding of GitLab' do
      expect(pipeline.security_scans.map(&:scan_type)).to eq(%w[dependency_scanning])
      expect(vulnerability_findings).to eq([gitlab_finding])
    end
  end

  context 'with a cdxgen SBOM that lists a package at three files and a GitLab SBOM' do
    let(:sbom_fixtures) { %w[cdxgen_versionless_reference gitlab_dependency_scanning_maven_bar] }

    it 'makes a finding at each file for the entry that references the package without a version' do
      cdxgen_findings = vulnerability_findings.select { |finding| finding.first == 'cyclonedx-cdxgen' }

      expect(cdxgen_findings).to contain_exactly(
        ['cyclonedx-cdxgen', 'CVE-2024-1', 'pom.xml', 'high'],
        ['cyclonedx-cdxgen', 'CVE-2024-1', 'foo/pom.xml', 'high'],
        ['cyclonedx-cdxgen', 'CVE-2024-1', 'bar/pom.xml', 'high']
      )
      expect(vulnerability_findings).to include(gitlab_finding)
    end
  end

  describe 'the vendor of the scanner' do
    where(:fixture, :external_id, :vendor) do
      'trivy_vulnerabilities' | 'cyclonedx-trivy' | 'Aqua Security Software Ltd.'
      'grype_without_vendor' | 'cyclonedx-grype' | 'Third party'
      'osv_vulnerabilities' | 'cyclonedx-unnamed' | 'Third party'
      'grype_with_long_vendor' | 'cyclonedx-grype' | 'Third party'
      'tool_name_with_nul' | 'cyclonedx-unnamed' | 'Third party'
    end

    with_them do
      let(:sbom_fixtures) { [fixture] }

      it 'stores the scan with its findings, and the vendor that the SBOM records or else a third party',
        :aggregate_failures do
        expect(project.vulnerability_scanners.where(external_id: external_id).pluck(:vendor)).to eq([vendor])
        expect(pipeline.security_scans.map(&:status)).to eq(%w[succeeded])
        expect(vulnerability_findings).not_to be_empty
      end
    end
  end

  context 'with a GitLab DS analyzer SBOM' do
    let(:sbom_fixtures) { %w[gitlab_dependency_scanning_maven_bar] }

    where(:enabled) { [[true], [false]] }

    with_them do
      it 'stores the findings of the advisory database whether third-party SBOM support is enabled or not' do
        expect(pipeline.security_scans.map(&:scan_type)).to eq(%w[dependency_scanning])
        expect(vulnerability_findings).to eq([gitlab_finding])
      end
    end
  end

  context 'with a GitLab DS analyzer SBOM and a Trivy SBOM of one project in one pipeline' do
    let(:sbom_fixtures) { %w[trivy_vulnerabilities gitlab_dependency_scanning_maven_bar] }

    it "keeps GitLab's finding and identifier row for the key that both share, and Trivy's other findings",
      :aggregate_failures do
      expect(vulnerability_findings.size).to eq(9)
      expect(vulnerability_findings).to include(gitlab_finding)
      expect(vulnerability_findings).not_to include(['cyclonedx-trivy', 'CVE-2015-7501', 'bar/pom.xml', 'high'])
      expect(vulnerability_findings.count { |finding| finding.first == 'cyclonedx-trivy' }).to eq(8)

      row = Vulnerabilities::Identifier.find_by(project_id: project.id, external_type: 'cve',
        external_id: 'CVE-2015-7501')

      expect(row).to have_attributes(name: 'CVE-2015-7501', url: 'https://nvd.example.test/CVE-2015-7501')
    end
  end
end
