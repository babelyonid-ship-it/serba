# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::StoreGroupedScansService, feature_category: :vulnerability_management do
  let_it_be(:report_type) { :dast }
  let_it_be(:build_1) { create(:ee_ci_build) }
  let_it_be(:build_2) { create(:ee_ci_build) }
  let_it_be(:build_3) { create(:ee_ci_build) }
  let_it_be(:build_4) { create(:ee_ci_build) }
  let_it_be(:artifact_1) { create(:ee_ci_job_artifact, report_type, job: build_1) }
  let_it_be(:artifact_2) { create(:ee_ci_job_artifact, report_type, job: build_2) }
  let_it_be(:artifact_3) { create(:ee_ci_job_artifact, report_type, job: build_3) }
  let_it_be(:artifact_with_missing_version) { create(:ee_ci_job_artifact, :dast_missing_version, job: build_4) }
  let_it_be(:pipeline) { artifact_1.job.pipeline }
  let_it_be(:pipeline_id) { pipeline.id }

  let(:artifacts) { [artifact_1, artifact_2, artifact_3, artifact_with_missing_version] }
  let(:security_report) { build_report(scan: scan_object) }
  let(:failure_security_report) { build_report(scan: failure_scan_object) }

  let(:scan_object) do
    ::Gitlab::Ci::Reports::Security::Scan.new(
      {
        "type" => report_type,
        "start_time" => "20241022T11:56:41",
        "end_time" => "20241022T11:57:39",
        "status" => "success"
      })
  end

  let(:failure_scan_object) do
    ::Gitlab::Ci::Reports::Security::Scan.new(
      {
        "type" => report_type,
        "start_time" => "20241022T11:56:41",
        "end_time" => "20241022T11:57:39",
        "status" => "failure"
      })
  end

  describe '.execute' do
    let(:mock_service_object) { instance_double(described_class, execute: true) }

    subject(:execute) { described_class.execute(artifacts, pipeline, report_type) }

    before do
      allow(described_class).to receive(:new)
        .with(artifacts, pipeline, report_type, lease_owner: nil).and_return(mock_service_object)
    end

    it 'delegates the call to an instance of `Security::StoreGroupedScansService`' do
      execute

      expect(described_class).to have_received(:new).with(artifacts, pipeline, report_type, lease_owner: nil)
      expect(mock_service_object).to have_received(:execute)
    end
  end

  describe '#execute' do
    let(:service_object) { described_class.new(artifacts, pipeline, report_type) }
    let(:empty_set) { Set.new }
    let(:start_time) { "20241022T11:56:41" }
    let(:scan_object) do
      ::Gitlab::Ci::Reports::Security::Scan.new(
        {
          "type" => report_type,
          "start_time" => start_time,
          "end_time" => "20241022T11:57:39",
          "status" => "success"
        })
    end

    subject(:store_scan_group) { service_object.execute }

    context 'when another job holds the lease', :clean_gitlab_redis_shared_state do
      let(:lease_key) { "#{described_class::LEASE_NAMESPACE}:#{pipeline.id}:#{report_type}" }

      before do
        Gitlab::ExclusiveLease.new(lease_key, timeout: 1.minute).try_obtain
        allow(Security::StoreScanService).to receive(:execute)
      end

      it 'raises LeaseTakenError without waiting for the lease', :aggregate_failures do
        expect_next_instance_of(Gitlab::ExclusiveLeaseHelpers::SleepingLock) do |lock|
          expect(lock).not_to receive(:sleep)
        end

        expect { store_scan_group }.to raise_error(described_class::LeaseTakenError) do |error|
          expect(error).to be_a(Gitlab::SidekiqMiddleware::RetryError)
        end
        expect(Security::StoreScanService).not_to have_received(:execute)
      end

      it 'clears the security reports of the artifacts' do
        artifacts.each { |artifact| allow(artifact).to receive(:clear_security_report) }

        expect { store_scan_group }.to raise_error(described_class::LeaseTakenError)
        expect(artifacts).to all(have_received(:clear_security_report))
      end
    end

    context 'with a lease owner', :clean_gitlab_redis_shared_state do
      let(:lease_key) { "#{described_class::LEASE_NAMESPACE}:#{pipeline.id}:#{report_type}" }
      let(:lease_owner) { 'job-id' }
      let(:service_object) { described_class.new(artifacts, pipeline, report_type, lease_owner: lease_owner) }

      before do
        allow(Security::StoreScanService).to receive(:execute)
      end

      context 'when an interrupted run of the same job still holds the lease' do
        before do
          Gitlab::ExclusiveLease.new(lease_key, timeout: 1.minute, uuid: lease_owner).try_obtain
        end

        it 'takes back the lease, stores the scans and releases the lease', :aggregate_failures do
          expect { store_scan_group }.not_to raise_error

          expect(Security::StoreScanService).to have_received(:execute).exactly(artifacts.size).times
          expect(Gitlab::ExclusiveLease.get_uuid(lease_key)).to be(false)
        end

        context 'when the store_scans_reentrant_lease feature flag is disabled' do
          before do
            stub_feature_flags(store_scans_reentrant_lease: false)
          end

          it 'raises LeaseTakenError', :aggregate_failures do
            expect { store_scan_group }.to raise_error(described_class::LeaseTakenError)

            expect(Security::StoreScanService).not_to have_received(:execute)
          end
        end
      end

      context 'when another job holds the lease' do
        before do
          Gitlab::ExclusiveLease.new(lease_key, timeout: 1.minute, uuid: 'other-job-id').try_obtain
        end

        it 'raises LeaseTakenError and keeps the lease of the other job', :aggregate_failures do
          expect { store_scan_group }.to raise_error(described_class::LeaseTakenError)

          expect(Security::StoreScanService).not_to have_received(:execute)
          expect(Gitlab::ExclusiveLease.get_uuid(lease_key)).to eq('other-job-id')
        end
      end

      context 'when no job holds the lease' do
        it 'renews the lease after each artifact', :aggregate_failures do
          expect_next_instance_of(Gitlab::ExclusiveLease) do |lease|
            expect(lease).to receive(:renew).exactly(artifacts.size).times.and_call_original
          end

          store_scan_group

          expect(Gitlab::ExclusiveLease.get_uuid(lease_key)).to be(false)
        end

        context 'when the store_scans_reentrant_lease feature flag is disabled' do
          before do
            stub_feature_flags(store_scans_reentrant_lease: false)
          end

          it 'takes the lease through in_lock and does not renew it', :aggregate_failures do
            expect_next_instance_of(Gitlab::ExclusiveLeaseHelpers::SleepingLock) do |lock|
              expect(lock).not_to receive(:renew)
            end

            store_scan_group

            expect(Security::StoreScanService).to have_received(:execute).exactly(artifacts.size).times
          end
        end
      end
    end

    context 'when there is a parsing error' do
      let(:expected_error) { Gitlab::Ci::Parsers::ParserError.new('Foo') }

      before do
        allow(Security::StoreScanService).to receive(:execute).and_raise(expected_error)
        allow(Gitlab::ErrorTracking).to receive(:track_exception)
      end

      it 'does not propagate the error to the caller' do
        expect { store_scan_group }.not_to raise_error
      end

      it 'tracks the error' do
        store_scan_group

        expect(Gitlab::ErrorTracking).to have_received(:track_exception).with(expected_error)
      end
    end

    context 'when two artifacts report the same findings' do
      let_it_be(:dedup_pipeline) { create(:ee_ci_pipeline) }
      let_it_be(:dedup_artifacts) do
        create_list(:ee_ci_build, 2, :success, pipeline: dedup_pipeline).map do |build|
          create(:ee_ci_job_artifact, report_type, job: build)
        end
      end

      let(:service_object) { described_class.new(dedup_artifacts, dedup_pipeline, report_type) }

      it 'marks the findings of only the first stored scan as deduplicated', :aggregate_failures do
        store_scan_group

        scans = Security::Scan.where(build_id: dedup_artifacts.map(&:job_id)).to_a
        findings_count = scans.first.findings.count

        expect(findings_count).to be_positive
        expect(scans.map { |scan| scan.findings.count }).to match_array([findings_count, findings_count])
        expect(scans.map { |scan| scan.findings.deduplicated.count }).to match_array([findings_count, 0])
      end
    end

    context 'when there is no error' do
      before do
        allow(Security::StoreScanService).to receive(:execute).and_return(true)
      end

      context 'schema validation' do
        before do
          artifacts.each do |artifact|
            allow(artifact).to receive(:security_reports).and_return([security_report])
          end
        end

        context 'when there is only one report' do
          let(:artifacts) { [artifact_1] }

          it 'accesses only the validated security reports', :aggregate_failures do
            store_scan_group

            expect(artifact_1).to have_received(:security_reports).with(validate: true).once
            expect(artifact_1).not_to have_received(:security_reports).with(no_args)
          end
        end

        context 'when there are more than one reports' do
          it 'accesses only the validated security reports', :aggregate_failures do
            store_scan_group

            artifacts.each do |artifact|
              expect(artifact).to have_received(:security_reports).with(validate: true).twice
              expect(artifact).not_to have_received(:security_reports).with(no_args)
            end
          end
        end
      end

      context 'when parsing the reports of the artifacts' do
        let(:artifacts) { [artifact_1, artifact_2, artifact_3] }

        it 'releases the reports of each artifact before it parses the next artifact', :aggregate_failures do
          reports_held_by_other_artifacts = []

          artifacts.each do |artifact|
            allow(artifact).to receive(:security_reports).and_wrap_original do |method, **kwargs|
              reports_held_by_other_artifacts << (artifacts - [artifact]).count do |other|
                other.strong_memoized?(:security_reports)
              end

              method.call(**kwargs)
            end
          end

          store_scan_group

          expect(reports_held_by_other_artifacts.size).to eq(artifacts.size * 2)
          expect(reports_held_by_other_artifacts).to all(be_zero)
          expect(artifacts.map { |artifact| artifact.strong_memoized?(:security_reports) }).to all(be(false))
        end

        it 'sorts with copies of the reports that hold only the scanner', :aggregate_failures do
          reports = artifacts.map do |artifact|
            build_report.tap do |report|
              report.add_finding(build(:ci_reports_security_finding))
              allow(artifact).to receive(:security_reports).and_return([report])
            end
          end

          compared_reports = []
          allow(Security::ScanArtifactComparator).to receive(:compare).and_wrap_original do |method, a, b|
            compared_reports.push(a.security_report, b.security_report)
            method.call(a, b)
          end

          store_scan_group

          expect(reports.map(&:findings)).to all(be_present)
          expect(compared_reports).not_to be_empty
          expect(compared_reports.map(&:findings)).to all(be_empty)
          expect(compared_reports.map { |report| report.scanner.external_id }).to all(eq('find_sec_bugs'))
        end
      end

      context 'when an artifact produces multiple reports (multi-run SARIF)' do
        let_it_be(:multi_run_build) { create(:ee_ci_build) }
        let_it_be(:multi_run_artifact) { create(:ee_ci_job_artifact, report_type, job: multi_run_build) }

        let(:report_a) { build_report(scan: scan_object) }
        let(:report_b) { build_report(scan: scan_object) }
        let(:artifacts) { [multi_run_artifact] }

        before do
          allow(multi_run_artifact).to receive(:security_reports).and_return([report_a, report_b])
        end

        it 'calls StoreScanService once per report with the correct report: kwarg' do
          store_scan_group

          expect(Security::StoreScanService).to have_received(:execute)
            .with(multi_run_artifact, empty_set, false, report: report_a).ordered
          expect(Security::StoreScanService).to have_received(:execute)
            .with(multi_run_artifact, empty_set, true, report: report_b).ordered
        end

        it 'threads the deduplicate flag through the reduce' do
          allow(Security::StoreScanService).to receive(:execute).and_return(false, true)

          store_scan_group

          # First call returns false (no dedup needed), second receives that false
          expect(Security::StoreScanService).to have_received(:execute)
            .with(multi_run_artifact, empty_set, false, report: report_a).ordered
          expect(Security::StoreScanService).to have_received(:execute)
            .with(multi_run_artifact, empty_set, false, report: report_b).ordered
        end
      end

      context 'when the artifacts are not dependency_scanning' do
        context "and reports doesn't pass schema validation" do
          let_it_be(:invalid_artifact_1) { create(:ee_ci_job_artifact, :dast_missing_version, job: create(:ee_ci_build)) }
          let_it_be(:invalid_artifact_2) { create(:ee_ci_job_artifact, :dast_missing_version, job: create(:ee_ci_build)) }
          let_it_be(:invalid_artifact_3) { create(:ee_ci_job_artifact, :dast_missing_version, job: create(:ee_ci_build)) }

          let(:artifacts) { [invalid_artifact_1, invalid_artifact_2, invalid_artifact_3] }

          before do
            artifacts.each do |artifact|
              allow(artifact).to receive(:security_reports).and_return([security_report])
            end
          end

          it 'calls the Security::StoreScanService with ordered artifacts' do
            store_scan_group

            expect(Security::StoreScanService).to have_received(:execute).with(invalid_artifact_1, empty_set, false, report: security_report).ordered
            expect(Security::StoreScanService).to have_received(:execute).with(invalid_artifact_2, empty_set, true, report: security_report).ordered
            expect(Security::StoreScanService).to have_received(:execute).with(invalid_artifact_3, empty_set, true, report: security_report).ordered
          end
        end

        context "some of the reports don't pass schema validation" do
          it 'calls the Security::StoreScanService with correctly ordered artifacts' do
            store_scan_group

            expect(Security::StoreScanService).to have_received(:execute).with(artifact_1, empty_set, false, report: anything).ordered
            expect(Security::StoreScanService).to have_received(:execute).with(artifact_2, empty_set, true, report: anything).ordered
            expect(Security::StoreScanService).to have_received(:execute).with(artifact_3, empty_set, true, report: anything).ordered
            expect(Security::StoreScanService).to have_received(:execute).with(artifact_with_missing_version, empty_set, true, report: anything).ordered
          end
        end

        context 'and report does pass schema validation' do
          it 'calls the Security::StoreScanService with ordered artifacts' do
            store_scan_group

            expect(Security::StoreScanService).to have_received(:execute).with(artifact_1, empty_set, false, report: anything).ordered
            expect(Security::StoreScanService).to have_received(:execute).with(artifact_2, empty_set, true, report: anything).ordered
            expect(Security::StoreScanService).to have_received(:execute).with(artifact_3, empty_set, true, report: anything).ordered
          end
        end
      end

      context 'when the artifacts are sast' do
        let_it_be(:sast_artifact_1) { create(:ee_ci_job_artifact, :sast, job: create(:ee_ci_build)) }
        let_it_be(:sast_artifact_2) { create(:ee_ci_job_artifact, :sast, job: create(:ee_ci_build)) }
        let_it_be(:sast_artifact_3) { create(:ee_ci_job_artifact, :sast, job: create(:ee_ci_build)) }

        let(:mock_report_1) { build_report(type: :sast, scan: scan_object, scanner: nil) }
        let(:mock_report_2) { build_report(type: :sast, scan: scan_object, scanner: build_scanner('bandit')) }
        let(:mock_report_3) { build_report(type: :sast, scan: scan_object, scanner: build_scanner('semgrep')) }
        let(:artifacts) { [sast_artifact_1, sast_artifact_2, sast_artifact_3] }

        before do
          allow(sast_artifact_1).to receive(:security_reports).and_return([mock_report_1])
          allow(sast_artifact_2).to receive(:security_reports).and_return([mock_report_2])
          allow(sast_artifact_3).to receive(:security_reports).and_return([mock_report_3])
        end

        it 'calls the Security::StoreScanService with ordered artifacts' do
          store_scan_group

          expect(Security::StoreScanService).to have_received(:execute).with(sast_artifact_2, empty_set, false, report: mock_report_2).ordered
          expect(Security::StoreScanService).to have_received(:execute).with(sast_artifact_3, empty_set, true, report: mock_report_3).ordered
          expect(Security::StoreScanService).to have_received(:execute).with(sast_artifact_1, empty_set, true, report: mock_report_1).ordered
        end
      end

      context 'when the artifacts are dependency_scanning' do
        let(:report_type) { :dependency_scanning }
        let(:mock_report_1) { build_report(scan: scan_object, scanner: nil) }
        let(:mock_report_2) { build_report(scan: scan_object, scanner: build_scanner('bundler_audit')) }
        let(:mock_report_3) { build_report(scan: scan_object, scanner: build_scanner('gemnasium')) }
        let(:artifacts) { [artifact_1, artifact_2, artifact_3] }

        before do
          allow(artifact_1).to receive(:security_reports).and_return([mock_report_1])
          allow(artifact_2).to receive(:security_reports).and_return([mock_report_2])
          allow(artifact_3).to receive(:security_reports).and_return([mock_report_3])
        end

        it 'calls the Security::StoreScanService with ordered artifacts' do
          store_scan_group

          expect(Security::StoreScanService).to have_received(:execute).with(artifact_2, empty_set, false, report: mock_report_2).ordered
          expect(Security::StoreScanService).to have_received(:execute).with(artifact_3, empty_set, true, report: mock_report_3).ordered
          expect(Security::StoreScanService).to have_received(:execute).with(artifact_1, empty_set, true, report: mock_report_1).ordered
        end
      end

      context 'when recording error rate metrics' do
        let(:labels) { { scan_type: report_type, feature_category: 'dynamic_application_security_testing' } }

        before do
          allow(artifact_1).to receive(:security_reports).and_return([security_report])
          allow(artifact_2).to receive(:security_reports).and_return([security_report])
        end

        context 'with success scans' do
          let(:artifacts) { [artifact_1, artifact_2] }

          it 'emits error rate' do
            expect(Gitlab::Metrics::SecurityScanSlis.error_rate).to receive(:increment)
                                                                      .with(error: false, labels: labels)
                                                                      .twice

            store_scan_group
          end

          context 'when feature flag disabled' do
            it 'does not emit error rate' do
              stub_feature_flags(security_scan_error_rate: false)

              expect(Gitlab::Metrics::SecurityScanSlis.error_rate).not_to receive(:increment)

              store_scan_group
            end
          end
        end

        context 'with failed scan' do
          let(:artifacts) { [artifact_1, artifact_2, artifact_3] }

          it 'emits error rate' do
            allow(artifact_3).to receive(:security_reports).and_return([failure_security_report])

            expect(Gitlab::Metrics::SecurityScanSlis.error_rate).to receive(:increment).with(error: false, labels: labels).twice
            expect(Gitlab::Metrics::SecurityScanSlis.error_rate).to receive(:increment).with(error: true, labels: labels).once

            store_scan_group
          end

          context 'when feature flag disabled' do
            it 'does not emit error rate' do
              stub_feature_flags(security_scan_error_rate: false)

              expect(Gitlab::Metrics::SecurityScanSlis.error_rate).not_to receive(:increment)

              store_scan_group
            end
          end
        end

        context 'with missing security report scan' do
          let(:artifacts) { [artifact_1, artifact_2, artifact_3] }

          before do
            allow(artifact_3).to receive(:security_reports).and_return([build_report(scan: nil)])
          end

          it 'does not emit error rate' do
            expect(Gitlab::Metrics::SecurityScanSlis.error_rate).to receive(:increment).with(error: false, labels: labels).twice

            store_scan_group
          end
        end
      end

      context 'when processing SEP and project SAST artifacts with ScanArtifactComparator' do
        let_it_be(:sep_build) { create(:ee_ci_build) }
        let_it_be(:project_build) { create(:ee_ci_build) }

        let_it_be(:sep_artifact) { create(:ee_ci_job_artifact, :sast, job: sep_build) }
        let_it_be(:project_artifact) { create(:ee_ci_job_artifact, :sast, job: project_build) }

        let(:sep_report) { build(:ci_reports_security_report, pipeline: sep_build.pipeline) }
        let(:project_report) { build(:ci_reports_security_report, pipeline: project_build.pipeline) }
        let(:artifacts) { [project_artifact, sep_artifact] }

        before do
          create(:ci_build_source, job: sep_build, source: :scan_execution_policy)
          create(:ci_build_source, job: project_build, source: :web)

          allow(sep_artifact).to receive(:security_reports).and_return([sep_report])
          allow(project_artifact).to receive(:security_reports).and_return([project_report])

          [sep_report, project_report].each do |report|
            allow(report).to receive(:scan).and_return(scan_object)
          end
        end

        it 'processes SEP artifact before project artifact' do
          store_scan_group

          expect(Security::StoreScanService).to have_received(:execute).with(sep_artifact, empty_set, false, report: sep_report).ordered
          expect(Security::StoreScanService).to have_received(:execute).with(project_artifact, empty_set, true, report: project_report).ordered
        end

        it 'parses each report only to store it', :aggregate_failures do
          store_scan_group

          expect(sep_artifact).to have_received(:security_reports).with(validate: true).once
          expect(project_artifact).to have_received(:security_reports).with(validate: true).once
        end
      end

      context 'when the artifacts differ in source and scanner' do
        let_it_be(:sources_and_scanners) do
          [
            [:web, 'semgrep'], [:scan_execution_policy, nil], [:web, 'bandit'], [:pipeline_execution_policy, 'semgrep'],
            [:web, nil], [:scan_execution_policy, 'bandit'], [:pipeline_execution_policy, 'bandit'], [:push, 'spotbugs']
          ]
        end

        let_it_be(:mixed_artifacts) do
          sources_and_scanners.map do |source, _scanner|
            create(:ee_ci_job_artifact, :sast, job: create(:ee_ci_build)).tap do |artifact|
              create(:ci_build_source, job: artifact.job, source: source)
            end
          end
        end

        let(:artifacts) { mixed_artifacts }

        before do
          artifacts.zip(sources_and_scanners).each do |artifact, (_source, scanner)|
            report = build_report(type: :sast, scan: scan_object, scanner: scanner && build_scanner(scanner))
            allow(artifact).to receive(:security_reports).and_return([report])
          end
        end

        it 'orders the artifacts as ScanArtifactComparator orders them with the full reports' do
          expected_order = artifacts.sort { |a, b| Security::ScanArtifactComparator.compare(a, b) }

          store_scan_group

          expected_order.each do |artifact|
            expect(Security::StoreScanService).to have_received(:execute).with(artifact, empty_set, anything, report: anything).ordered
          end
        end
      end
    end
  end

  def build_report(type: report_type, scan: nil, scanner: build_scanner('find_sec_bugs'))
    build(:ci_reports_security_report, type: type, pipeline: pipeline, scan: scan, scanner: scanner)
  end

  def build_scanner(external_id)
    build(:ci_reports_security_scanner, external_id: external_id)
  end
end
