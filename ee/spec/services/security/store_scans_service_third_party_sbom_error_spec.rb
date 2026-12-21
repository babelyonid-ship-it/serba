# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::StoreScansService, 'with a third-party SBOM whose findings cannot be made',
  feature_category: :software_composition_analysis do
  let_it_be(:project) { create(:project, :small_repo) }
  let_it_be(:pipeline) do
    create(:ee_ci_pipeline, :success, project: project, user: create(:user), ref: project.default_branch,
      sha: project.commit.id)
  end

  let_it_be(:sast_artifact) do
    create(:ee_ci_job_artifact, :sast, job: create(:ee_ci_build, :success, pipeline: pipeline, project: project))
  end

  let_it_be(:sbom_artifact) do
    create(:ee_ci_job_artifact, file_type: :cyclonedx, file_format: :gzip,
      job: create(:ee_ci_build, :success, pipeline: pipeline, project: project),
      file: fixture_file_upload('ee/spec/fixtures/sbom/third_party/trivy_vulnerabilities.cdx.json.gz',
        'application/x-gzip'))
  end

  let(:scans) { pipeline.security_scans.index_by(&:scan_type) }
  let(:ingested_report_types) { Vulnerabilities::Finding.where(project_id: project.id).pluck(:report_type).uniq }

  before do
    stub_licensed_features(dependency_scanning: true, sast: true, security_dashboard: true)
    Security::ProjectTrackedContexts::FindOrCreateService.from_pipeline(pipeline).execute
    allow(Security::StoreSecurityReportsByProjectWorker).to receive(:perform_async)
    allow_next_instance_of(Gitlab::VulnerabilityScanning::ThirdParty::EntryFindingBuilder) do |builder|
      allow(builder).to receive(:findings).and_raise(NoMethodError, "undefined method 'id' for nil")
    end

    described_class.execute(pipeline)
    Security::Ingestion::IngestReportsService.execute(pipeline)
  end

  it 'stores the scan of the SBOM with a ParsingError and no finding' do
    expect(scans['dependency_scanning']).to be_report_error
    expect(scans['dependency_scanning'].processing_errors).to eq(
      [{ 'type' => 'ParsingError', 'message' => 'Failed to read the vulnerability entries of the SBOM' }]
    )
    expect(scans['dependency_scanning'].findings).to be_empty
  end

  it 'stores the SAST scan and ingests its findings' do
    expect(scans['sast']).to be_succeeded
    expect(ingested_report_types).to eq(%w[sast])
  end

  it 'schedules the ingestion of the pipeline' do
    expect(Security::StoreSecurityReportsByProjectWorker).to have_received(:perform_async).with(project.id)
  end
end
