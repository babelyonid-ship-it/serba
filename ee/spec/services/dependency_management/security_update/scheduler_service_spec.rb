# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DependencyManagement::SecurityUpdate::SchedulerService, feature_category: :dependency_management do
  let_it_be(:project) { create(:project) }

  def make_vuln(severity: :high, solution: 'Upgrade to version 7.0.0 or above.', state: :detected)
    create(:vulnerability, state, severity,
      project: project,
      report_type: :dependency_scanning,
      findings: [build(:vulnerabilities_finding, :identifier,
        project: project,
        report_type: :dependency_scanning,
        solution: solution,
        raw_metadata: '{}')])
  end

  def make_occurrence(component_name:, vulns:, package_manager: 'bundler', purl_type: 'gem', **attributes)
    component = create(:sbom_component, purl_type: purl_type, name: component_name)
    component_version = create(:sbom_component_version, component: component, version: '6.0.0')

    create(:sbom_occurrence,
      project: project,
      package_manager: package_manager,
      component: component,
      component_version: component_version,
      **attributes).tap do |o|
      vulns.each { |v| create(:sbom_occurrences_vulnerability, occurrence: o, vulnerability: v) }
      o.reload
    end
  end

  def record_batch_proposal(merge_request, occurrence)
    create(:dependency_management_remediation,
      project: project, merge_request: merge_request, purl_type: occurrence.purl_type,
      package_name: occurrence.component_name, input_file_path: occurrence.input_file_path.to_s,
      current_version: occurrence.version)
  end

  def stub_finders_by_severity(occurrences_by_severity = {}, package_manager = 'bundler')
    allow(DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder)
      .to receive(:new)
      .and_return(
        instance_double(
          DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder,
          execute_in_batches: nil
        )
      )

    %i[critical high medium low].each do |severity|
      finder = instance_double(DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder)
      occurrences = occurrences_by_severity.fetch(severity, [])

      allow(DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder)
        .to receive(:new)
        .with(project: project, package_manager: package_manager, severity_level: severity)
        .and_return(finder)

      allow(finder).to receive(:execute_in_batches) do |&block|
        block.call(occurrences) unless occurrences.empty?
      end
    end
  end

  def expect_ordered_finder_calls(severities, package_manager: 'bundler')
    severities.each do |severity|
      expect(DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder)
        .to receive(:new)
        .with(project: project, package_manager: package_manager, severity_level: severity)
        .ordered
        .and_return(
          instance_double(
            DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder,
            execute_in_batches: nil
          )
        )
    end
  end

  def expect_no_finder_calls(severities, package_manager: anything)
    severities.each do |severity|
      expect(DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder)
        .not_to receive(:new)
        .with(project: project, package_manager: package_manager, severity_level: severity)
    end
  end

  describe '.execute' do
    before do
      stub_finders_by_severity
    end

    it 'calls execute on the new instance' do
      instance = described_class.new(project: project)

      allow(described_class).to receive(:new).with(project: project)
        .and_return(instance)
      expect(instance).to receive(:execute).and_call_original

      described_class.execute(project: project)
    end
  end

  describe '#execute' do
    subject(:execute) { described_class.new(project: project).execute }

    context 'when project is nil' do
      let(:project) { nil }

      it { is_expected.to be_nil }
    end

    context 'when project has vulnerable occurrences' do
      # Redis TTLs do not follow travel_to, so this ages the keys by hand.
      def let_time_pass(duration)
        Gitlab::Redis::SharedState.with do |redis|
          redis.scan_each(match: 'dependency_management:remediation*').to_a.each do |key|
            ttl = redis.ttl(key)
            ttl <= duration.to_i ? redis.del(key) : redis.expire(key, ttl - duration.to_i)
          end
        end
      end

      let_it_be_with_reload(:profile) do
        create(:security_scan_profile, :dependency_scanning_post_processing,
          namespace: project.namespace,
          projects: [project])
      end

      let!(:trigger) do
        create(:security_scan_profile_trigger, scan_profile: profile, trigger_type: trigger_type,
          configuration_values: wrap_auto_remediation(configuration))
      end

      let(:trigger_type) { :sbom_ingested }
      let(:configuration) { {} }

      let(:critical_vuln)       { make_vuln(severity: :critical, solution: 'Upgrade to version 8.0.0 or above.') }
      let(:high_vuln)           { make_vuln(severity: :high,     solution: 'Upgrade to version 7.0.0 or above.') }
      let(:vuln_1)              { make_vuln(severity: :high,     solution: 'Upgrade to version 7.0.0 or above.') }
      let(:vuln_2)              { make_vuln(severity: :high,     solution: 'Upgrade to version 7.1.0 or above.') }
      let(:remediable_vuln)     { make_vuln(severity: :high,     solution: 'Upgrade to version 7.0.0 or above.') }
      let(:unsolved_vuln)       { make_vuln(severity: :high,     solution: nil) }
      let(:non_remediable_vuln) do
        make_vuln(severity: :high, solution: 'Unfortunately, there is no solution available yet.')
      end

      let(:single_vuln_occurrence)      { make_occurrence(component_name: 'rails', vulns: [critical_vuln]) }
      let(:mixed_severity_occurrence)   do
        make_occurrence(component_name: 'lodash', vulns: [high_vuln, critical_vuln])
      end

      let(:same_severity_occurrence)    { make_occurrence(component_name: 'lodash',   vulns: [vuln_1, vuln_2]) }
      let(:unsolved_occurrence)         { make_occurrence(component_name: 'rails',    vulns: [unsolved_vuln]) }
      let(:non_remediable_occurrence)   { make_occurrence(component_name: 'rails',    vulns: [non_remediable_vuln]) }
      let(:second_occurrence)           do
        make_occurrence(component_name: 'nokogiri', vulns: [make_vuln(solution: 'Upgrade to latest version.')])
      end

      let(:mixed_remediable_occurrence) do
        make_occurrence(component_name: 'lodash', vulns: [remediable_vuln, non_remediable_vuln])
      end

      let(:update_service) { instance_double(DependencyManagement::SecurityUpdate::UpdateService) }

      def wrap_auto_remediation(config)
        { 'auto_remediation' => config }
      end

      before do
        stub_licensed_features(security_scan_profiles: true)

        allow(DependencyManagement::SecurityUpdate::UpdateService)
          .to receive(:new).with(project: project).and_return(update_service)

        allow(Gitlab::ApplicationRateLimiter).to receive(:throttled?).and_call_original
        %i[dependency_management_scheduler_run dependency_management_scheduler_reschedule].each do |key|
          allow(Gitlab::ApplicationRateLimiter).to receive(:throttled?)
            .with(key, scope: { project: project }).and_return(false)
        end
      end

      context 'when the service account cannot create merge requests' do
        let_it_be(:project) { create(:project, :merge_requests_private) }
        let_it_be_with_reload(:profile) do
          create(:security_scan_profile, :dependency_scanning_post_processing,
            namespace: project.namespace,
            projects: [project])
        end

        def add_service_account(role)
          create(:service_account,
            provisioned_by_project: project,
            organization: project.organization,
            name: DependencyManagement::ProvisionServiceAccountService::SERVICE_ACCOUNT_NAME
          ).tap { |account| project.add_member(account, role) }
        end

        before do
          stub_finders_by_severity(critical: [single_vuln_occurrence])
        end

        context 'with an existing Guest account' do
          before do
            add_service_account(:guest)
          end

          it 'skips the project without starting any workload' do
            expect(DependencyManagement::SecurityUpdate::UpdateService).not_to receive(:new)

            execute
          end

          it 'logs the reason' do
            allow(Gitlab::AppLogger).to receive(:info)

            execute

            expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
              Labkit::Fields::CLASS_NAME => described_class.name,
              'denial_reason' => 'merge_requests_private'
            ))
          end

          context 'with an open remediation merge request due a refresh' do
            let(:finder) { instance_double(DependencyManagement::SecurityUpdate::OpenRemediationsFinder) }
            let(:merge_request) do
              instance_double(MergeRequest, iid: 1, id: 1, source_branch: 'dependency-management/rails-6.x',
                vulnerability_merge_request_links: [
                  instance_double(Vulnerabilities::MergeRequestLink, id: 2, vulnerability: critical_vuln)
                ])
            end

            before do
              allow(DependencyManagement::SecurityUpdate::OpenRemediationsFinder)
                .to receive(:new).with(project: project).and_return(finder)
              allow(finder).to receive(:execute).and_return([merge_request])
              allow(DependencyManagement::SecurityUpdate::RefreshCooldown).to receive(:elapsed?).and_return(true)
              allow(DependencyManagement::SecurityUpdate::RefreshCooldown).to receive(:hold_head)
              stub_finders_by_severity
            end

            it 'does not refresh it either' do
              expect(DependencyManagement::SecurityUpdate::UpdateService).not_to receive(:new)

              execute
            end
          end
        end

        context 'when no service account exists yet' do
          it 'schedules, leaving provisioning and the check to UpdateService' do
            expect(update_service).to receive(:execute).and_return(ServiceResponse.success)

            execute
          end

          context 'when UpdateService refuses the first occurrence' do
            before do
              stub_finders_by_severity(critical: [single_vuln_occurrence, second_occurrence])
            end

            it 'stops the walk instead of refusing every occurrence' do
              expect(update_service).to receive(:execute).once.and_return(ServiceResponse.error(
                message: 'Service account cannot create merge requests',
                reason: :merge_requests_private
              ))

              execute
            end
          end
        end

        context 'when the service account has the Reporter role' do
          before do
            add_service_account(:reporter)
          end

          it 'schedules' do
            expect(update_service).to receive(:execute).and_return(ServiceResponse.success)

            execute
          end
        end
      end

      context 'when occurrence can be remediated' do
        before do
          stub_finders_by_severity(critical: [single_vuln_occurrence])
        end

        it 'passes a Request with the correct vulnerability to UpdateService' do
          expect(update_service).to receive(:execute) do |request|
            expect(request).to be_a(DependencyManagement::SecurityUpdate::Request)
            expect(request.vulnerability).to eq(critical_vuln)
            expect(request.sbom_occurrence).to eq(single_vuln_occurrence)
            ServiceResponse.success
          end

          execute
        end

        it 'does not call UpdateService again when it fails' do
          allow(update_service).to receive(:execute).and_return(ServiceResponse.error(message: 'Failed'))

          trigger.configuration.update!(configuration: wrap_auto_remediation('open_merge_requests_limit' => 1))
          stub_finders_by_severity(critical: [single_vuln_occurrence, second_occurrence])

          # The first call fails so the limit is never reached; both occurrences are attempted.
          # This confirms a failed response does not count toward the open MR limit.
          expect(update_service).to receive(:execute).twice

          execute
        end

        it 'stops the scan when the repository config is invalid' do
          stub_finders_by_severity(critical: [single_vuln_occurrence, second_occurrence])

          expect(update_service).to receive(:execute).once
            .and_return(ServiceResponse.error(message: 'bad config', reason: :invalid_repository_config))

          execute
        end

        it 'stops fetching batches once the scan is finished' do
          second_batch = instance_double(Array)
          finder = instance_double(DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder)
          allow(DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder)
            .to receive(:new).and_return(finder)
          allow(finder).to receive(:execute_in_batches).and_yield([single_vuln_occurrence]).and_yield(second_batch)
          allow(update_service).to receive(:execute)
            .and_return(ServiceResponse.error(message: 'bad config', reason: :invalid_repository_config))

          expect(second_batch).not_to receive(:each)

          execute
        end

        it 'tracks the trigger event when UpdateService succeeds' do
          allow(update_service).to receive(:execute).and_return(ServiceResponse.success)

          expect { execute }
            .to trigger_internal_events('trigger_dependency_management_auto_remediation_request')
            .with(
              project: project,
              additional_properties: { purl_type: 'gem' }
            )
        end

        it 'does not track the trigger event when UpdateService fails' do
          allow(update_service).to receive(:execute).and_return(ServiceResponse.error(message: 'Failed'))

          expect { execute }
            .not_to trigger_internal_events('trigger_dependency_management_auto_remediation_request')
        end
      end

      context 'when occurrence has multiple vulnerabilities' do
        context 'when all vulnerabilities are remediable' do
          before do
            stub_finders_by_severity(critical: [mixed_severity_occurrence])
          end

          it 'selects the highest severity vulnerability' do
            expect(update_service).to receive(:execute) do |request|
              expect(request.vulnerability).to eq(critical_vuln)
              ServiceResponse.success
            end

            execute
          end
        end

        context 'when vulnerabilities share the same severity' do
          before do
            stub_finders_by_severity(critical: [same_severity_occurrence])
          end

          it 'selects the vulnerability with the lower id as a tiebreaker' do
            expect(update_service).to receive(:execute) do |request|
              expect(request.vulnerability).to eq(vuln_1)
              ServiceResponse.success
            end

            execute
          end
        end

        context 'when some vulnerabilities are not remediable' do
          before do
            stub_finders_by_severity(critical: [mixed_remediable_occurrence])
          end

          it 'picks the remediable vulnerability' do
            expect(update_service).to receive(:execute) do |request|
              expect(request.vulnerability).to eq(remediable_vuln)
              ServiceResponse.success
            end

            execute
          end
        end

        %i[resolved dismissed].product(%i[detected confirmed]).each do |inactive_state, active_state|
          context "when the lower id vulnerability is #{inactive_state} and the other is #{active_state}" do
            let(:inactive_vuln) { make_vuln(state: inactive_state) }
            let(:active_vuln) { make_vuln(state: active_state) }

            before do
              stub_finders_by_severity(
                critical: [make_occurrence(component_name: 'lodash', vulns: [inactive_vuln, active_vuln])]
              )
            end

            it 'picks the active vulnerability' do
              expect(update_service).to receive(:execute) do |request|
                expect(request.vulnerability).to eq(active_vuln)
                ServiceResponse.success
              end

              execute
            end
          end
        end

        context 'when the only fixable vulnerability is below the severity threshold' do
          let(:configuration) { { 'severity_level' => 'critical' } }

          before do
            unsolved_critical = make_vuln(severity: :critical, solution: nil)
            fixable_low = make_vuln(severity: :low)

            stub_finders_by_severity(
              critical: [make_occurrence(component_name: 'lodash', vulns: [unsolved_critical, fixable_low])]
            )
          end

          it 'does not schedule a remediation' do
            expect(update_service).not_to receive(:execute)

            execute
          end
        end

        context 'when the severity threshold is info' do
          let(:configuration) { { 'severity_level' => 'info' } }

          it 'picks a low vulnerability, as the threshold means low and above' do
            fixable_low = make_vuln(severity: :low)
            stub_finders_by_severity(low: [make_occurrence(component_name: 'lodash', vulns: [fixable_low])])

            expect(update_service).to receive(:execute) do |request|
              expect(request.vulnerability).to eq(fixable_low)
              ServiceResponse.success
            end

            execute
          end

          it 'skips the info vulnerability, as the threshold means low and above' do
            unsolved_low = make_vuln(severity: :low, solution: nil)
            fixable_info = make_vuln(severity: :info)
            stub_finders_by_severity(
              low: [make_occurrence(component_name: 'lodash', vulns: [unsolved_low, fixable_info])]
            )

            expect(update_service).not_to receive(:execute)

            execute
          end
        end
      end

      context 'when no vulnerability is remediable' do
        shared_examples 'skips the occurrence' do
          it 'does not call UpdateService' do
            expect(update_service).not_to receive(:execute)

            execute
          end
        end

        context 'when the solution is blank' do
          before do
            stub_finders_by_severity(critical: [unsolved_occurrence])
          end

          it_behaves_like 'skips the occurrence'
        end

        context 'when the solution indicates no fix is available' do
          before do
            stub_finders_by_severity(critical: [non_remediable_occurrence])
          end

          it_behaves_like 'skips the occurrence'
        end
      end

      context 'when the MR limit is reached before the next package manager' do
        let(:configuration) { { 'open_merge_requests_limit' => 0 } }

        before do
          stub_finders_by_severity
        end

        it 'stops iterating package managers' do
          expect(DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder)
            .not_to receive(:new)

          execute
        end
      end

      context 'when the MR limit is reached between occurrences in the same batch' do
        let(:configuration) { { 'open_merge_requests_limit' => 1 } }

        before do
          stub_finders_by_severity(critical: [single_vuln_occurrence, second_occurrence])

          allow(update_service).to receive(:execute).and_return(ServiceResponse.success)
        end

        it 'does not process the second occurrence' do
          expect(update_service).to receive(:execute).once

          execute
        end
      end

      described_class.const_get(:SUPPORTED_PACKAGE_MANAGERS, false).each do |package_manager|
        context "when the remediable occurrence uses #{package_manager}" do
          let(:remediable_occurrence) do
            make_occurrence(
              component_name: 'log4j-core',
              vulns: [critical_vuln],
              package_manager: package_manager,
              purl_type: Sbom::PurlType::Converter.purl_type_for_pkg_manager(package_manager)
            )
          end

          before do
            stub_finders_by_severity({ critical: [remediable_occurrence] }, package_manager)
          end

          it 'schedules a remediation through UpdateService' do
            expect(update_service).to receive(:execute) do |request|
              expect(request.sbom_occurrence).to eq(remediable_occurrence)
              ServiceResponse.success
            end

            execute
          end
        end
      end

      context 'when iterating severity levels' do
        let(:configuration) { { 'severity_level' => 'low' } }

        before do
          stub_finders_by_severity
        end

        it 'queries finder in critical → high → medium → low order' do
          expect_ordered_finder_calls(%i[critical high medium low])

          execute
        end
      end

      context 'when attached remediation profile has custom configuration values' do
        context 'with a custom open_merge_requests_limit' do
          let(:configuration) { { 'open_merge_requests_limit' => 5 } }
          let_it_be(:third_occurrence) do
            make_occurrence(component_name: 'sidekiq', vulns: [make_vuln(solution: 'Upgrade to 7.0.0.')])
          end

          let_it_be(:fourth_occurrence) do
            make_occurrence(component_name: 'puma', vulns: [make_vuln(solution: 'Upgrade to 6.0.0.')])
          end

          before do
            stub_finders_by_severity(
              critical: [single_vuln_occurrence, second_occurrence, third_occurrence, fourth_occurrence]
            )
            allow(update_service).to receive(:execute).and_return(ServiceResponse.success)
          end

          it 'uses the profile limit instead of the default constant' do
            expect(update_service).to receive(:execute).exactly(4).times

            execute
          end
        end

        context 'with open_merge_requests_limit set to 0' do
          let(:configuration) { { 'open_merge_requests_limit' => 0 } }

          before do
            stub_finders_by_severity(critical: [single_vuln_occurrence])
          end

          it 'does not schedule any remediations' do
            expect(update_service).not_to receive(:execute)

            execute
          end
        end

        context 'with severity_level set to critical' do
          let(:configuration) { { 'severity_level' => 'critical' } }

          before do
            stub_finders_by_severity
          end

          it 'only iterates the critical severity level' do
            described_class.const_get(:SUPPORTED_PACKAGE_MANAGERS, false).each do |package_manager|
              expect_ordered_finder_calls([:critical], package_manager: package_manager)
            end
            expect_no_finder_calls(%i[high medium low])

            execute
          end
        end

        context 'with severity_level set to medium' do
          let(:configuration) { { 'severity_level' => 'medium' } }

          before do
            stub_finders_by_severity
          end

          it 'iterates critical → high → medium only, skipping low' do
            expect_ordered_finder_calls(%i[critical high medium])
            expect_no_finder_calls([:low], package_manager: 'bundler')

            execute
          end
        end

        context 'with severity_level set outside the supported levels' do
          let(:configuration) { { 'severity_level' => 'info' } }

          before do
            stub_finders_by_severity
          end

          it 'falls back to all severity levels' do
            expect_ordered_finder_calls(%i[critical high medium low])

            execute
          end
        end

        context 'with an empty configuration' do
          let(:configuration) { {} }

          before do
            stub_finders_by_severity
          end

          it 'applies default high severity threshold' do
            expect_ordered_finder_calls(%i[critical high])
            expect_no_finder_calls(%i[medium low], package_manager: 'bundler')

            execute
          end
        end
      end

      context 'when no remediation profile is resolved' do
        before do
          stub_finders_by_severity(critical: [single_vuln_occurrence, second_occurrence])
          allow(update_service).to receive(:execute).and_return(ServiceResponse.success)
        end

        shared_examples 'does nothing' do
          it 'does not query the finder' do
            expect(DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder)
              .not_to receive(:new)

            execute
          end

          it 'does not instantiate or execute UpdateService' do
            expect(DependencyManagement::SecurityUpdate::UpdateService).not_to receive(:new)
            expect(update_service).not_to receive(:execute)

            execute
          end

          it 'does not check the run limit or query open merge requests' do
            expect(Gitlab::ApplicationRateLimiter).not_to receive(:throttled?)
            expect(DependencyManagement::SecurityUpdate::OpenRemediationsFinder).not_to receive(:new)

            execute
          end
        end

        context 'when the security_scan_profiles licensed feature is unavailable' do
          before do
            stub_licensed_features(security_scan_profiles: false)
          end

          it_behaves_like 'does nothing'
        end

        context 'without a sbom_ingested trigger' do
          before do
            trigger.destroy!
          end

          it_behaves_like 'does nothing'
        end

        context 'when no profile is attached to the project' do
          before do
            profile.projects.delete(project)
          end

          it_behaves_like 'does nothing'
        end
      end

      context 'with the per-project run limit' do
        let(:run_key) { :dependency_management_scheduler_run }
        let(:reschedule_key) { :dependency_management_scheduler_reschedule }

        def run_scheduler(**args)
          described_class.new(project: project, **args).execute
        end

        def expect_scans(count)
          expect(DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder)
            .to have_received(:new)
            .with(project: project, package_manager: 'bundler', severity_level: :critical)
            .exactly(count).times
        end

        def throttle_line(key)
          hash_including(
            'message' => 'DependencyManagement: scheduler run throttled',
            Labkit::Fields::GL_PROJECT_ID => project.id,
            'rate_limit_key' => key
          )
        end

        before do
          stub_finders_by_severity(critical: [single_vuln_occurrence])
          allow(update_service).to receive(:execute).and_return(ServiceResponse.success)
          allow(Gitlab::AppLogger).to receive(:info).and_call_original
        end

        it 'throttles a second run in the same window' do
          allow(Gitlab::ApplicationRateLimiter).to receive(:throttled?)
            .with(run_key, scope: { project: project }).and_return(false, true)

          2.times { run_scheduler }

          expect_scans(1)
          expect(Gitlab::AppLogger).to have_received(:info).with(throttle_line(run_key)).once
        end

        it 'checks reschedules against their own key' do
          run_scheduler(skip_dismissed_branches: true)

          expect(Gitlab::ApplicationRateLimiter).to have_received(:throttled?)
            .with(reschedule_key, scope: { project: project })
          expect(Gitlab::ApplicationRateLimiter).not_to have_received(:throttled?).with(run_key, anything)
        end

        it 'skips the open merge request query when throttled' do
          allow(Gitlab::ApplicationRateLimiter).to receive(:throttled?)
            .with(run_key, scope: { project: project }).and_return(true)

          expect(DependencyManagement::SecurityUpdate::OpenRemediationsFinder).not_to receive(:new)

          run_scheduler
        end

        context 'with the real limiter', :clean_gitlab_redis_rate_limiting do
          before do
            allow(Gitlab::ApplicationRateLimiter).to receive(:throttled?).and_call_original
          end

          it 'admits one run and one reschedule per window' do
            run_scheduler
            run_scheduler
            run_scheduler(skip_dismissed_branches: true)
            run_scheduler(skip_dismissed_branches: true)

            expect_scans(2)
            expect(Gitlab::AppLogger).to have_received(:info).with(throttle_line(run_key)).once
            expect(Gitlab::AppLogger).to have_received(:info).with(throttle_line(reschedule_key)).once
          end

          it 'admits every run when the period setting is 0' do
            stub_application_setting(security_update_scheduler_project_period_in_seconds: 0)

            2.times { run_scheduler }
            2.times { run_scheduler(skip_dismissed_branches: true) }

            expect_scans(4)
            expect(Gitlab::AppLogger).not_to have_received(:info).with(throttle_line(run_key))
            expect(Gitlab::AppLogger).not_to have_received(:info).with(throttle_line(reschedule_key))
          end
        end
      end

      context 'when the project already has open auto-remediation merge requests' do
        let(:configuration) { { 'open_merge_requests_limit' => 3 } }

        let(:service_account) do
          create(:user, :service_account, name: DependencyManagement::ProvisionServiceAccountService::SERVICE_ACCOUNT_NAME)
        end

        def open_existing_remediation_mrs(count)
          project.add_member(service_account, :guest)
          allow(project).to receive(:dependency_management_service_account).and_return(service_account)

          count.times do |i|
            create(:merge_request, :opened,
              target_project: project, source_project: project, author: service_account,
              source_branch: "remediation-#{i}", target_branch: "main-#{i}",
              skip_branch_existence_check: true)
          end
        end

        before do
          allow(update_service).to receive(:execute).and_return(ServiceResponse.success)
        end

        context 'and the limit is already reached' do
          before do
            open_existing_remediation_mrs(3)
            stub_finders_by_severity(critical: [single_vuln_occurrence])
          end

          it 'does not schedule any new remediations' do
            expect(update_service).not_to receive(:execute)

            execute
          end
        end

        context 'and remaining slots are available' do
          before do
            open_existing_remediation_mrs(2)
            stub_finders_by_severity(critical: [single_vuln_occurrence, second_occurrence])
          end

          it 'schedules remediations only up to the remaining limit' do
            expect(update_service).to receive(:execute).once.and_return(ServiceResponse.success)

            execute
          end
        end
      end

      context 'when an open remediation MR already exists for the dependency branch',
        :clean_gitlab_redis_shared_state do
        let(:service_account) do
          create(:user, :service_account, name: DependencyManagement::ProvisionServiceAccountService::SERVICE_ACCOUNT_NAME)
        end

        before do
          project.add_member(service_account, :guest)
          allow(project).to receive(:dependency_management_service_account).and_return(service_account)
          allow(update_service).to receive(:execute).and_return(ServiceResponse.success)

          # single_vuln_occurrence is `rails` at 6.0.0 -> dependency-management/rails-6.x
          merge_request = create(:merge_request, :opened,
            target_project: project, source_project: project, author: service_account,
            source_branch: 'dependency-management/rails-6.x', target_branch: 'main',
            skip_branch_existence_check: true)

          # As CreateMergeRequestService would have left it: inside the refresh cooldown.
          DependencyManagement::SecurityUpdate::RefreshCooldown.start(merge_request)

          stub_finders_by_severity(critical: [single_vuln_occurrence, second_occurrence])
        end

        it 'skips the dependency with an open MR and schedules only the others' do
          expect(update_service).to receive(:execute).once do |request|
            expect(request.sbom_occurrence).to eq(second_occurrence)
            ServiceResponse.success
          end

          execute
        end

        context 'when every vulnerable dependency already has an open MR' do
          before do
            stub_finders_by_severity(critical: [single_vuln_occurrence])
          end

          it 'does not schedule any remediation' do
            expect(update_service).not_to receive(:execute)

            execute
          end
        end
      end

      context 'when batching is off and an open batch merge request covers an occurrence' do
        let(:service_account) do
          create(:user, :service_account, name: DependencyManagement::ProvisionServiceAccountService::SERVICE_ACCOUNT_NAME)
        end

        let!(:batch) { open_batch_merge_request('Gemfile.lock', bumped: [single_vuln_occurrence]) }

        def open_batch_merge_request(input_file_path, bumped:)
          source_branch = DependencyManagement::SecurityUpdate::BatchRequest.source_ref_for('bundler', input_file_path)

          create(:merge_request, :opened,
            target_project: project, source_project: project, author: service_account,
            source_branch: source_branch, target_branch: 'main',
            skip_branch_existence_check: true).tap do |merge_request|
            bumped.each do |occurrence|
              record_batch_proposal(merge_request, occurrence)
              occurrence.vulnerabilities.each { |vulnerability| link(merge_request, vulnerability, :auto_remediation) }
            end
          end
        end

        def link(merge_request, vulnerability, source)
          create(:vulnerabilities_merge_request_link, merge_request: merge_request, vulnerability: vulnerability,
            source: source)
        end

        before do
          project.add_member(service_account, :guest)
          allow(project).to receive(:dependency_management_service_account).and_return(service_account)

          stub_finders_by_severity(critical: [single_vuln_occurrence, second_occurrence])
        end

        it 'schedules only the occurrences no open batch covers' do
          expect(update_service).to receive(:execute).once do |request|
            expect(request.sbom_occurrence).to eq(second_occurrence)
            ServiceResponse.success
          end

          execute
        end

        context 'when the open batch links an occurrence it does not bump' do
          using RSpec::Parameterized::TableSyntax

          where(:case_name, :source, :detached_row) do
            'a bump that failed'                      | :auto_remediation | false
            'a bump that failed after an earlier run' | :auto_remediation | true
            'a link a person added'                   | :unknown          | false
          end

          with_them do
            before do
              link(batch, second_occurrence.vulnerabilities.first, source)
              record_batch_proposal(nil, second_occurrence) if detached_row
            end

            it 'still schedules it' do
              expect(update_service).to receive(:execute).once do |request|
                expect(request.sbom_occurrence).to eq(second_occurrence)
                ServiceResponse.success
              end

              execute
            end
          end
        end

        context 'when more open batch merge requests cover more occurrences' do
          let(:configuration) { { 'open_merge_requests_limit' => 10 } }

          it 'runs the same number of queries' do
            allow(update_service).to receive(:execute).and_return(ServiceResponse.success)
            control = ActiveRecord::QueryRecorder.new(skip_cached: false) { described_class.new(project: project).execute }

            covered = Array.new(2) do |i|
              make_occurrence(component_name: "covered-#{i}", vulns: [make_vuln], input_file_path: 'api/Gemfile.lock')
            end
            open_batch_merge_request('api/Gemfile.lock', bumped: covered)
            stub_finders_by_severity(critical: [single_vuln_occurrence, second_occurrence, *covered])

            expect { described_class.new(project: project).execute }.not_to exceed_all_query_limit(control)
          end
        end
      end

      context 'when the open remediation MR on the branch is conflicted', :clean_gitlab_redis_shared_state do
        let(:finder) { instance_double(DependencyManagement::SecurityUpdate::OpenRemediationsFinder) }
        let(:vulnerability_link) do
          instance_double(Vulnerabilities::MergeRequestLink, id: 2, vulnerability: critical_vuln)
        end

        # source_branch_sha differs from the target, i.e. the workload has committed
        # something. The branch-at-target case overrides it.
        let(:merge_request) do
          instance_double(MergeRequest, iid: 1, id: 1, source_branch: 'dependency-management/rails-6.x',
            source_branch_exists?: true, target_branch_exists?: true,
            source_branch_sha: 'source-sha', target_branch_sha: 'target-sha',
            vulnerability_merge_request_links: [vulnerability_link])
        end

        # Default: still inside the cooldown, so a refresh here is attributable to the
        # conflict alone.
        let(:cooldown_elapsed) { false }

        before do
          allow(DependencyManagement::SecurityUpdate::RefreshCooldown)
            .to receive(:elapsed?).with(merge_request).and_return(cooldown_elapsed)

          # single_vuln_occurrence is `rails` at 6.0.0 -> dependency-management/rails-6.x
          allow(DependencyManagement::SecurityUpdate::OpenRemediationsFinder)
            .to receive(:new).with(project: project).and_return(finder)
          allow(finder).to receive(:execute).and_return([merge_request])

          conflict_result = Gitlab::MergeRequests::Mergeability::CheckResult
            .public_send(conflicted ? :failed : :success)
          conflict_check = instance_double(MergeRequests::Mergeability::CheckConflictStatusService,
            execute: conflict_result)
          allow(MergeRequests::Mergeability::CheckConflictStatusService)
            .to receive(:new).with(merge_request: merge_request, params: {}).and_return(conflict_check)

          allow(update_service).to receive(:execute).and_return(ServiceResponse.success)

          stub_finders_by_severity(critical: [single_vuln_occurrence])
        end

        context 'when the merge request cannot be merged' do
          let(:conflicted) { true }

          it 'refreshes the branch instead of skipping it' do
            expect(update_service).to receive(:execute) do |request|
              expect(request.sbom_occurrence).to eq(single_vuln_occurrence)
              ServiceResponse.success
            end

            execute
          end

          it 'refreshes at the limit without admitting a new merge request' do
            trigger.configuration.update!(configuration: wrap_auto_remediation('open_merge_requests_limit' => 1))
            stub_finders_by_severity(critical: [single_vuln_occurrence, second_occurrence])

            # The refresh proceeds even though the limit is reached - it updates an MR that
            # is already open. second_occurrence must not get an MR on top of that.
            expect(update_service).to receive(:execute).once do |request|
              expect(request.sbom_occurrence).to eq(single_vuln_occurrence)
              ServiceResponse.success
            end

            execute
          end

          context 'when the merge request has multiple linked vulnerabilities' do
            before do
              # high_vuln is linked to its own occurrence, not single_vuln_occurrence, so
              # picking the wrong link would refresh the wrong occurrence. The older link is
              # placed last so array position alone cannot pick the right one.
              make_occurrence(component_name: 'nokogiri', vulns: [high_vuln])
              older_vulnerability_link = instance_double(Vulnerabilities::MergeRequestLink,
                id: 1, vulnerability: high_vuln)

              allow(merge_request).to receive(:vulnerability_merge_request_links)
                .and_return([vulnerability_link, older_vulnerability_link])
            end

            it 'refreshes using the most recently linked vulnerability' do
              expect(update_service).to receive(:execute) do |request|
                expect(request.vulnerability).to eq(critical_vuln)
                expect(request.sbom_occurrence).to eq(single_vuln_occurrence)
                ServiceResponse.success
              end

              execute
            end
          end

          context 'when the scheduler runs again before the branch head moves' do
            def cooldown_key
              "#{DependencyManagement::SecurityUpdate::RefreshCooldown::KEY_PREFIX}:#{merge_request.id}"
            end

            def run_scheduler(times)
              times.times { described_class.new(project: project).execute }
            end

            it 'refreshes the head once' do
              run_scheduler(3)

              expect(update_service).to have_received(:execute).once
            end

            it 'refreshes again once a commit moves the head' do
              run_scheduler(1)
              allow(merge_request).to receive(:source_branch_sha).and_return('new-source-sha')
              run_scheduler(1)

              expect(update_service).to have_received(:execute).twice
            end

            it 'logs the conflicted refresh it starts, and not the ones it holds back' do
              allow(Gitlab::AppLogger).to receive(:info)

              run_scheduler(2)

              expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
                'message' => 'DependencyManagement: refreshing a conflicted auto-remediation merge request'
              )).once
            end

            context 'when the refresh cooldown elapsed on the first run' do
              before do
                allow(DependencyManagement::SecurityUpdate::RefreshCooldown)
                  .to receive(:elapsed?).with(merge_request).and_return(true, false)
              end

              it 'does not start a conflict refresh beside the cooldown refresh' do
                run_scheduler(2)

                expect(update_service).to have_received(:execute).once
              end
            end

            context 'when the cooldown period passes and the head still has not moved' do
              before do
                allow(DependencyManagement::SecurityUpdate::RefreshCooldown).to receive(:elapsed?).and_call_original
                DependencyManagement::SecurityUpdate::RefreshCooldown.start(merge_request)
              end

              it 'refreshes the head once per cooldown period' do
                run_scheduler(1)
                let_time_pass(8.hours)
                run_scheduler(1)
                let_time_pass(2.hours)
                run_scheduler(1)

                expect(update_service).to have_received(:execute).twice
              end
            end

            context 'when the first refresh starts no workload' do
              using RSpec::Parameterized::TableSyntax

              before do
                allow(DependencyManagement::SecurityUpdate::RefreshCooldown).to receive(:elapsed?).and_call_original
              end

              where(:entry, :reason, :refreshes) do
                :cooldown | :history_unchecked   | 2
                :cooldown | :branch_not_writable | 1
                :cooldown | nil                  | 1
                :conflict | :history_unchecked   | 2
                :conflict | nil                  | 1
              end

              with_them do
                it 'tries again on the next run only after a hold' do
                  DependencyManagement::SecurityUpdate::RefreshCooldown.start(merge_request) if entry == :conflict
                  allow(update_service).to receive(:execute).and_return(
                    ServiceResponse.error(message: 'no workload', reason: reason), ServiceResponse.success
                  )

                  run_scheduler(2)

                  expect(update_service).to have_received(:execute).exactly(refreshes).times
                end
              end

              context 'when the hold can end on its own' do
                it 'checks the branch again on every run' do
                  allow(update_service).to receive(:execute)
                    .and_return(ServiceResponse.error(message: 'held', reason: :history_unchecked))

                  run_scheduler(3)

                  expect(update_service).to have_received(:execute).exactly(3).times
                end
              end

              context 'when the hold cannot end on its own' do
                def lasting_hold
                  ServiceResponse.error(message: 'held', reason: :human_owned, payload: { lasting_hold: true })
                end

                where(entry: [:cooldown, :conflict])

                with_them do
                  it 'checks the branch once per short window, not on every run' do
                    DependencyManagement::SecurityUpdate::RefreshCooldown.start(merge_request) if entry == :conflict
                    allow(update_service).to receive(:execute).and_return(lasting_hold)

                    run_scheduler(3)

                    expect(update_service).to have_received(:execute).once
                  end
                end

                it 'refreshes on the first run after the short window, and keeps the full window after that',
                  :aggregate_failures do
                  allow(update_service).to receive(:execute).and_return(lasting_hold, ServiceResponse.success)

                  run_scheduler(2)
                  expect(update_service).to have_received(:execute).once

                  let_time_pass(15.minutes)
                  run_scheduler(2)
                  ttl = Gitlab::Redis::SharedState.with { |redis| redis.ttl(cooldown_key) }
                  expect(update_service).to have_received(:execute).twice
                  expect(ttl).to be_within(5).of(DependencyManagement::SecurityUpdate::RefreshCooldown::PERIOD.to_i)
                end
              end
            end

            context 'when the refresh cooldown would expire during the conflict refresh' do
              before do
                allow(DependencyManagement::SecurityUpdate::RefreshCooldown).to receive(:elapsed?).and_call_original
                DependencyManagement::SecurityUpdate::RefreshCooldown.start(merge_request)
                Gitlab::Redis::SharedState.with { |redis| redis.expire(cooldown_key, 60) }
              end

              it 'restarts the cooldown, so no cooldown refresh starts beside it' do
                run_scheduler(1)

                ttl = Gitlab::Redis::SharedState.with { |redis| redis.ttl(cooldown_key) }

                expect(update_service).to have_received(:execute).once
                expect(ttl).to be_within(5).of(DependencyManagement::SecurityUpdate::RefreshCooldown::PERIOD.to_i)
              end
            end
          end
        end

        context 'when checking the conflict status raises' do
          let(:conflicted) { true }

          before do
            allow(MergeRequests::Mergeability::CheckConflictStatusService)
              .to receive(:new).with(merge_request: merge_request, params: {}).and_raise(StandardError, 'boom')
          end

          it 'tracks the error and does not refresh' do
            expect(Gitlab::ErrorTracking).to receive(:track_exception)
              .with(an_instance_of(StandardError), hash_including(source_branch: merge_request.source_branch))
            expect(update_service).not_to receive(:execute)

            execute
          end
        end

        context 'when the merge request can still be merged' do
          let(:conflicted) { false }

          it 'skips the branch' do
            expect(update_service).not_to receive(:execute)

            execute
          end
        end

        context 'when the branch no longer exists' do
          let(:conflicted) { true }

          before do
            allow(merge_request).to receive(:source_branch_exists?).and_return(false)
          end

          it 'does not attempt a refresh' do
            expect(MergeRequests::Mergeability::CheckConflictStatusService).not_to receive(:new)
            expect(update_service).not_to receive(:execute)

            execute
          end
        end

        # A branch sitting at the target has no commits, which is recorded as unmergeable.
        # Refreshing it would launch a workload on every run.
        context 'when the branch sits at the target and has no commits yet' do
          let(:conflicted) { true }

          before do
            allow(merge_request).to receive(:source_branch_sha).and_return('target-sha')
          end

          it 'does not treat it as conflicted' do
            expect(MergeRequests::Mergeability::CheckConflictStatusService).not_to receive(:new)
            expect(update_service).not_to receive(:execute)

            execute
          end
        end

        context 'when the conflict state has not been computed yet' do
          let(:conflicted) { false }

          before do
            conflict_check = instance_double(MergeRequests::Mergeability::CheckConflictStatusService,
              execute: Gitlab::MergeRequests::Mergeability::CheckResult.checking)
            allow(MergeRequests::Mergeability::CheckConflictStatusService)
              .to receive(:new).with(merge_request: merge_request, params: {}).and_return(conflict_check)
            allow(merge_request).to receive(:check_mergeability)
          end

          it 'asks for the answer out of band rather than assuming there is no conflict' do
            expect(merge_request).to receive(:check_mergeability).with(async: true)

            execute
          end

          it 'does not refresh on this run' do
            expect(update_service).not_to receive(:execute)

            execute
          end
        end

        context 'when the merge request is mergeable but the cooldown has elapsed' do
          let(:conflicted) { false }
          let(:cooldown_elapsed) { true }

          it 'refreshes the branch so a newer version can be picked up' do
            expect(update_service).to receive(:execute) do |request|
              expect(request.sbom_occurrence).to eq(single_vuln_occurrence)
              ServiceResponse.success
            end

            execute
          end

          it 'does not read the conflict state, which cannot change the outcome' do
            expect(MergeRequests::Mergeability::CheckConflictStatusService).not_to receive(:new)

            execute
          end
        end

        context 'when the refresh fails on an invalid repository config' do
          let(:conflicted) { true }

          it 'stops without logging a refresh failure or scanning' do
            expect(update_service).to receive(:execute).once
              .and_return(ServiceResponse.error(message: 'bad config', reason: :invalid_repository_config))
            expect(Gitlab::AppLogger).not_to receive(:error)
            expect(DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder).not_to receive(:new)

            execute
          end

          context 'with batch updates enabled' do
            let(:configuration) { { 'batch_updates' => true } }

            it 'stops before the batched scan' do
              expect(update_service).to receive(:execute).once
                .and_return(ServiceResponse.error(message: 'bad config', reason: :invalid_repository_config))
              expect(DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder).not_to receive(:new)

              execute
            end
          end
        end

        context 'when the refresh is denied' do
          let(:conflicted) { true }

          it 'stops without logging a refresh failure or scanning' do
            expect(update_service).to receive(:execute).once.and_return(ServiceResponse.error(
              message: 'Service account cannot create merge requests',
              reason: :access_denied
            ))
            expect(Gitlab::AppLogger).not_to receive(:error)
            expect(DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder).not_to receive(:new)

            execute
          end
        end

        context 'when the refresh raises a git error' do
          let(:conflicted) { true }

          before do
            stub_finders_by_severity(critical: [single_vuln_occurrence, second_occurrence])
          end

          it 'tracks it and still opens a merge request for the next dependency' do
            expect(update_service).to receive(:execute).twice.and_invoke(
              ->(_) { raise Gitlab::Git::CommandError, 'boom' },
              ->(request) { ServiceResponse.success.tap { expect(request.sbom_occurrence).to eq(second_occurrence) } }
            )
            expect(Gitlab::ErrorTracking).to receive(:track_exception)
              .with(an_instance_of(Gitlab::Git::CommandError), hash_including(merge_request_iid: merge_request.iid))

            execute
          end
        end

        context 'when the refresh leaves the branch alone' do
          let(:conflicted) { true }

          it 'does not log a refresh failure' do
            allow(update_service).to receive(:execute)
              .and_return(ServiceResponse.error(message: 'skip', reason: :branch_not_writable))
            expect(Gitlab::AppLogger).not_to receive(:error)

            execute
          end
        end

        context 'when the refresh itself fails' do
          let(:conflicted) { true }

          it 'logs the failure rather than passing over it silently' do
            allow(update_service).to receive(:execute).and_return(ServiceResponse.error(message: 'boom'))

            expect(Gitlab::AppLogger).to receive(:error).with(
              hash_including(
                'message' => 'DependencyManagement: failed to refresh an auto-remediation merge request',
                Labkit::Fields::ERROR_MESSAGE => 'boom'
              )
            )

            execute
          end
        end
      end

      context 'when the open remediation MR is no longer backed by an actionable vulnerability' do
        let(:finder) { instance_double(DependencyManagement::SecurityUpdate::OpenRemediationsFinder) }
        let(:links) do
          [instance_double(Vulnerabilities::MergeRequestLink, id: 1, vulnerability: linked_vulnerability)]
        end

        let(:merge_request) do
          instance_double(MergeRequest, iid: 1, source_branch: 'dependency-management/rails-6.x',
            vulnerability_merge_request_links: links)
        end

        before do
          allow(DependencyManagement::SecurityUpdate::OpenRemediationsFinder)
            .to receive(:new).with(project: project).and_return(finder)
          allow(finder).to receive(:execute).and_return([merge_request])

          allow(update_service).to receive(:execute).and_return(ServiceResponse.success)

          stub_finders_by_severity(critical: [single_vuln_occurrence])
        end

        shared_examples 'leaves the merge request alone' do
          it 'does not refresh it' do
            expect(update_service).not_to receive(:execute)

            execute
          end

          it 'does not run a mergeability check' do
            expect(MergeRequests::Mergeability::CheckConflictStatusService).not_to receive(:new)

            execute
          end
        end

        context 'when the merge request has no linked vulnerability' do
          let(:links) { [] }
          let(:linked_vulnerability) { nil }

          it_behaves_like 'leaves the merge request alone'
        end

        context 'when the vulnerability is no longer detected or confirmed' do
          let(:linked_vulnerability) { make_vuln(severity: :critical, state: :dismissed) }

          it_behaves_like 'leaves the merge request alone'
        end

        context 'when the vulnerability no longer has a fix available' do
          let(:linked_vulnerability) do
            make_vuln(severity: :critical, solution: 'Unfortunately, there is no solution available')
          end

          it_behaves_like 'leaves the merge request alone'
        end

        context 'when the vulnerability no longer has an sbom occurrence' do
          let(:linked_vulnerability) { make_vuln(severity: :critical) }

          it_behaves_like 'leaves the merge request alone'
        end
      end

      context 'when a maintainer closed the remediation MR for a dependency branch' do
        let(:service_account) do
          create(:user, :service_account, name: DependencyManagement::ProvisionServiceAccountService::SERVICE_ACCOUNT_NAME)
        end

        let(:maintainer) { create(:user) }

        before do
          project.add_member(service_account, :guest)
          allow(project).to receive(:dependency_management_service_account).and_return(service_account)
          allow(update_service).to receive(:execute).and_return(ServiceResponse.success)

          # single_vuln_occurrence is `rails` at 6.0.0 -> dependency-management/rails-6.x
          create(:merge_request, :closed, :with_closed_by,
            target_project: project, source_project: project, author: service_account,
            source_branch: 'dependency-management/rails-6.x', target_branch: 'main',
            skip_branch_existence_check: true, closed_by: maintainer)

          stub_finders_by_severity(critical: [single_vuln_occurrence, second_occurrence])
        end

        context 'on a reschedule run (skip_dismissed_branches: true)' do
          it 'skips the dismissed dependency and schedules only the others' do
            expect(update_service).to receive(:execute).once do |request|
              expect(request.sbom_occurrence).to eq(second_occurrence)
              ServiceResponse.success
            end

            described_class.new(project: project, skip_dismissed_branches: true).execute
          end

          # The row is not dismissed, so the closed merge request on the branch decides.
          context 'when a later remediation on the branch merged' do
            before do
              create(:dependency_management_remediation, :merged,
                project: project,
                purl_type: single_vuln_occurrence.purl_type,
                package_name: single_vuln_occurrence.component_name,
                input_file_path: single_vuln_occurrence.input_file_path.to_s,
                current_version: single_vuln_occurrence.version)
            end

            it 'still skips the dismissed dependency' do
              expect(update_service).to receive(:execute).once do |request|
                expect(request.sbom_occurrence).to eq(second_occurrence)
                ServiceResponse.success
              end

              described_class.new(project: project, skip_dismissed_branches: true).execute
            end
          end
        end

        context 'on an initial run (skip_dismissed_branches: false)' do
          it 'still schedules the dismissed dependency so resurfacing can be evaluated' do
            expect(update_service).to receive(:execute).twice.and_return(ServiceResponse.success)

            described_class.new(project: project).execute
          end
        end
      end

      context 'when the dismissal is recorded in the remediations table' do
        before do
          allow(update_service).to receive(:execute).and_return(ServiceResponse.success)

          create(:dependency_management_remediation, :dismissed,
            project: project,
            purl_type: single_vuln_occurrence.purl_type,
            package_name: single_vuln_occurrence.component_name,
            input_file_path: single_vuln_occurrence.input_file_path.to_s,
            current_version: single_vuln_occurrence.version)

          stub_finders_by_severity(critical: [single_vuln_occurrence, second_occurrence])
        end

        context 'on a reschedule run (skip_dismissed_branches: true)' do
          it 'skips the dismissed dependency without needing the merge request' do
            expect(update_service).to receive(:execute).once do |request|
              expect(request.sbom_occurrence).to eq(second_occurrence)
              ServiceResponse.success
            end

            described_class.new(project: project, skip_dismissed_branches: true).execute
          end
        end

        context 'on an initial run (skip_dismissed_branches: false)' do
          it 'still schedules the dismissed dependency so a newer version can resurface' do
            expect(update_service).to receive(:execute).twice.and_return(ServiceResponse.success)

            described_class.new(project: project).execute
          end
        end
      end

      context 'when batch updates are enabled', :clean_gitlab_redis_shared_state do
        let(:configuration) { { 'batch_updates' => true } }
        let(:lock_critical) do
          make_occurrence(component_name: 'rails', vulns: [critical_vuln], input_file_path: 'Gemfile.lock')
        end

        let(:lock_high_first) do
          make_occurrence(component_name: 'nokogiri', vulns: [vuln_1], input_file_path: 'Gemfile.lock')
        end

        let(:other_lock) do
          make_occurrence(component_name: 'rack', vulns: [high_vuln], input_file_path: 'api/Gemfile.lock')
        end

        let(:service_account) do
          create(:user, :service_account, name: DependencyManagement::ProvisionServiceAccountService::SERVICE_ACCOUNT_NAME)
        end

        let(:submitted) { [] }

        def batch_ref(input_file_path)
          DependencyManagement::SecurityUpdate::BatchRequest.source_ref_for('bundler', input_file_path)
        end

        def lock_high_second
          make_occurrence(component_name: 'puma', vulns: [vuln_2], input_file_path: 'Gemfile.lock')
        end

        def use_service_account
          project.add_member(service_account, :guest)
          allow(project).to receive(:dependency_management_service_account).and_return(service_account)
        end

        def open_remediation_merge_request(source_branch)
          use_service_account

          create(:merge_request, :opened,
            target_project: project, source_project: project, author: service_account,
            source_branch: source_branch, target_branch: 'main', skip_branch_existence_check: true)
        end

        def open_batch_merge_request(input_file_path, linked: [])
          open_remediation_merge_request(batch_ref(input_file_path)).tap do |merge_request|
            linked.each do |vulnerability|
              create(:vulnerabilities_merge_request_link, merge_request: merge_request, vulnerability: vulnerability)
            end
          end
        end

        def refresh_succeeds_after(first_response)
          allow(update_service).to receive(:execute).and_invoke(
            first_response,
            ->(request) { ServiceResponse.success.tap { submitted << request } }
          )
        end

        before do
          allow(update_service).to receive(:execute) do |request|
            submitted << request
            ServiceResponse.success
          end
        end

        it 'submits one batch per lockfile across severity levels, critical first', :aggregate_failures do
          stub_finders_by_severity(critical: [lock_critical], high: [lock_high_first, lock_high_second])

          execute

          expect(submitted.size).to eq(1)
          expect(submitted.first).to be_a(DependencyManagement::SecurityUpdate::BatchRequest)
          expect(submitted.first.source_ref).to eq(batch_ref('Gemfile.lock'))
          expect(submitted.first.dependency_names).to eq(%w[rails nokogiri puma])
        end

        it 'pairs each occurrence with its most severe remediable vulnerability' do
          unsolved_critical = make_vuln(severity: :critical, solution: nil)
          occurrence = make_occurrence(component_name: 'rails', vulns: [unsolved_critical, high_vuln],
            input_file_path: 'Gemfile.lock')
          stub_finders_by_severity(critical: [occurrence])

          execute

          expect(submitted.first.remediation_pairs)
            .to eq([{ occurrence_id: occurrence.id, vulnerability_id: high_vuln.id }])
        end

        it 'pairs each occurrence with an active vulnerability' do
          resolved_vuln = make_vuln(state: :resolved)
          active_vuln = make_vuln
          occurrence = make_occurrence(component_name: 'rails', vulns: [resolved_vuln, active_vuln],
            input_file_path: 'Gemfile.lock')
          stub_finders_by_severity(critical: [occurrence])

          execute

          expect(submitted.first.remediation_pairs)
            .to eq([{ occurrence_id: occurrence.id, vulnerability_id: active_vuln.id }])
        end

        it 'leaves out an occurrence with no lockfile path' do
          no_lockfile = make_occurrence(component_name: 'rack', vulns: [high_vuln])
          # The factory fills the path from the occurrence's source.
          no_lockfile.update_column(:input_file_path, nil)
          stub_finders_by_severity(critical: [lock_critical], high: [no_lockfile])

          execute

          expect(submitted.map(&:dependency_names)).to eq([%w[rails]])
        end

        context 'when the only fixable vulnerability is below the severity threshold' do
          let(:configuration) { { 'batch_updates' => true, 'severity_level' => 'critical' } }

          it 'submits no batch' do
            unsolved_critical = make_vuln(severity: :critical, solution: nil)
            fixable_low = make_vuln(severity: :low)
            occurrence = make_occurrence(component_name: 'rails', vulns: [unsolved_critical, fixable_low],
              input_file_path: 'Gemfile.lock')
            stub_finders_by_severity(critical: [occurrence])

            execute

            expect(submitted).to be_empty
          end
        end

        it 'submits a separate batch for each lockfile' do
          stub_finders_by_severity(critical: [lock_critical], high: [other_lock])

          execute

          expect(submitted.map(&:source_ref))
            .to contain_exactly(batch_ref('Gemfile.lock'), batch_ref('api/Gemfile.lock'))
        end

        it 'tracks the trigger event once per request, as the single-dependency flow does' do
          stub_finders_by_severity(critical: [lock_critical], high: [lock_high_first])

          expect { execute }
            .to trigger_internal_events('trigger_dependency_management_auto_remediation_request')
            .with(project: project, additional_properties: { purl_type: 'gem' })
            .twice
        end

        it 'logs what the run admitted and left out' do
          stub_finders_by_severity(critical: [lock_critical], high: [other_lock])
          DependencyManagement::SecurityUpdate::WorkloadInFlight.claim(project, batch_ref('api/Gemfile.lock'))

          allow(Gitlab::AppLogger).to receive(:info)
          expect(Gitlab::AppLogger).to receive(:info).with(hash_including(
            'message' => 'DependencyManagement: batched scheduler run', 'submitted_lockfiles' => 1,
            'in_flight_lockfiles' => 1, 'limited_lockfiles' => 0, 'dismissed_lockfiles' => 0,
            'capped_occurrences' => 0
          ))

          execute
        end

        it 'logs the lockfiles it refreshed and the ones it left in flight' do
          open_batch_merge_request('Gemfile.lock')
          open_batch_merge_request('api/Gemfile.lock')
          DependencyManagement::SecurityUpdate::WorkloadInFlight.claim(project, batch_ref('api/Gemfile.lock'))
          stub_finders_by_severity(critical: [lock_critical], high: [other_lock])
          allow(Gitlab::AppLogger).to receive(:info)

          execute

          expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
            'message' => 'DependencyManagement: batched scheduler run', 'refreshed_lockfiles' => 1,
            'refresh_in_flight_lockfiles' => 1
          ))
        end

        it 'runs the same number of queries however many occurrences a lockfile holds' do
          allow(project).to receive(:default_branch).and_return('main')
          make_occurrence(component_name: 'rails', vulns: [critical_vuln], input_file_path: 'Gemfile.lock',
            highest_severity: :critical)
          control = ActiveRecord::QueryRecorder.new(skip_cached: false) { described_class.new(project: project).execute }
          DependencyManagement::SecurityUpdate::WorkloadInFlight.release(project, batch_ref('Gemfile.lock'))

          make_occurrence(component_name: 'nokogiri', vulns: [vuln_1], input_file_path: 'Gemfile.lock',
            highest_severity: :critical)
          make_occurrence(component_name: 'puma', vulns: [vuln_2], input_file_path: 'Gemfile.lock',
            highest_severity: :critical)

          expect { described_class.new(project: project).execute }.not_to exceed_all_query_limit(control)
          expect(submitted.last.dependency_names).to eq(%w[rails nokogiri puma])
        end

        it 'starts one workload when two runs come seconds apart' do
          stub_finders_by_severity(critical: [lock_critical])

          2.times { described_class.new(project: project).execute }

          expect(submitted.size).to eq(1)
        end

        context 'when a workload for a lockfile is in flight' do
          let(:configuration) { { 'batch_updates' => true, 'open_merge_requests_limit' => 1 } }

          before do
            DependencyManagement::SecurityUpdate::WorkloadInFlight.claim(project, batch_ref('Gemfile.lock'))
          end

          it 'does not submit the lockfile, which keeps its slot' do
            stub_finders_by_severity(critical: [lock_critical], high: [other_lock])

            execute

            expect(submitted).to be_empty
          end

          it 'keeps the slot when another lockfile comes first in the scan' do
            DependencyManagement::SecurityUpdate::WorkloadInFlight.release(project, batch_ref('Gemfile.lock'))
            DependencyManagement::SecurityUpdate::WorkloadInFlight.claim(project, batch_ref('api/Gemfile.lock'))
            stub_finders_by_severity(critical: [lock_critical], high: [other_lock])

            execute

            expect(submitted).to be_empty
          end
        end

        context 'when the last workload for a lockfile failed' do
          let(:configuration) { { 'batch_updates' => true, 'open_merge_requests_limit' => 1 } }

          before do
            DependencyManagement::SecurityUpdate::WorkloadInFlight.back_off(project, batch_ref('Gemfile.lock'))
          end

          it 'skips the lockfile and gives its slot to another lockfile' do
            stub_finders_by_severity(critical: [lock_critical], high: [other_lock])

            execute

            expect(submitted.map(&:source_ref)).to eq([batch_ref('api/Gemfile.lock')])
          end

          it 'counts the lockfile in the run log' do
            stub_finders_by_severity(critical: [lock_critical], high: [other_lock])
            allow(Gitlab::AppLogger).to receive(:info)

            execute

            expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
              'message' => 'DependencyManagement: batched scheduler run', 'submitted_lockfiles' => 1,
              'backed_off_lockfiles' => 1
            ))
          end
        end

        context 'when another run claims the lockfile after this run admitted it' do
          it 'does not submit the lockfile' do
            stub_finders_by_severity(critical: [lock_critical])
            allow(DependencyManagement::SecurityUpdate::WorkloadInFlight).to receive(:claim).and_return(false)

            execute

            expect(submitted).to be_empty
          end
        end

        context 'when the first run fails to submit' do
          it 'releases the claim, so the next run submits the lockfile again' do
            stub_finders_by_severity(critical: [lock_critical])
            allow(update_service).to receive(:execute)
              .and_return(ServiceResponse.error(message: 'Failed'), ServiceResponse.success)

            2.times { described_class.new(project: project).execute }

            expect(update_service).to have_received(:execute).twice
          end
        end

        context 'when the first submission raises' do
          it 'releases the claim and re-raises, so the next run submits the lockfile again' do
            stub_finders_by_severity(critical: [lock_critical])
            calls = 0
            allow(update_service).to receive(:execute) do
              calls += 1
              raise Gitlab::Git::CommandError, 'boom' if calls == 1

              ServiceResponse.success
            end

            expect { described_class.new(project: project).execute }.to raise_error(Gitlab::Git::CommandError)
            described_class.new(project: project).execute

            expect(update_service).to have_received(:execute).twice
          end
        end

        context 'when the per-batch cap bites' do
          let(:configuration) { { 'batch_updates' => true, 'max_updates_per_batch' => 2 } }

          it 'fills the batch critical first and leaves the overflow for the next run' do
            stub_finders_by_severity(critical: [lock_critical], high: [lock_high_first, lock_high_second])

            execute

            expect(submitted.first.dependency_names).to eq(%w[rails nokogiri])
          end

          it 'counts dependencies, so a second occurrence of one package takes no slot', :aggregate_failures do
            component = lock_critical.component
            second_rails = create(:sbom_occurrence, project: project, package_manager: 'bundler',
              component: component, input_file_path: 'Gemfile.lock',
              component_version: create(:sbom_component_version, component: component, version: '6.1.0'))
            create(:sbom_occurrences_vulnerability, occurrence: second_rails, vulnerability: high_vuln)
            stub_finders_by_severity(critical: [lock_critical], high: [second_rails.reload, lock_high_first])

            execute

            expect(submitted.first.requests.size).to eq(3)
            expect(submitted.first.dependency_names).to eq(%w[rails nokogiri])
          end
        end

        context 'when every slot is taken and every admitted batch is full' do
          let(:configuration) do
            { 'batch_updates' => true, 'open_merge_requests_limit' => 1, 'max_updates_per_batch' => 1 }
          end

          it 'stops the scan without loading the remaining severity levels' do
            stub_finders_by_severity(critical: [lock_critical], high: [other_lock])

            execute

            expect(DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder)
              .not_to have_received(:new).with(hash_including(severity_level: :high))
          end
        end

        context 'when the open merge request limit allows one new lockfile' do
          let(:configuration) { { 'batch_updates' => true, 'open_merge_requests_limit' => 1 } }

          it 'stops admitting lockfiles at the limit' do
            stub_finders_by_severity(critical: [lock_critical], high: [other_lock])

            execute

            expect(submitted.map(&:source_ref)).to eq([batch_ref('Gemfile.lock')])
          end

          it 'stops at the next package manager, where no admitted lockfile can grow' do
            stub_finders_by_severity(critical: [lock_critical])

            execute

            expect(DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder)
              .not_to have_received(:new).with(hash_including(package_manager: 'maven'))
          end

          it 'builds no request for an occurrence it cannot admit' do
            stub_finders_by_severity(critical: [lock_critical], high: [other_lock])

            expect(DependencyManagement::SecurityUpdate::Request).to receive(:new).once.and_call_original

            execute
          end

          it 'gives no slot to a lockfile whose occurrences have no fix' do
            unsolved = make_occurrence(component_name: 'rails', vulns: [unsolved_vuln], input_file_path: 'Gemfile.lock')
            stub_finders_by_severity(high: [unsolved, other_lock])

            execute

            expect(submitted.map(&:source_ref)).to eq([batch_ref('api/Gemfile.lock')])
          end
        end

        context 'when an open merge request already takes a slot' do
          let(:configuration) { { 'batch_updates' => true, 'open_merge_requests_limit' => 2 } }

          before do
            open_remediation_merge_request('remediation-0')
          end

          it 'admits only the lockfiles the remaining slots allow' do
            stub_finders_by_severity(critical: [lock_critical], high: [other_lock])

            execute

            expect(submitted.map(&:source_ref)).to eq([batch_ref('Gemfile.lock')])
          end
        end

        context 'when a single-dependency merge request is open for an occurrence' do
          before do
            # lock_critical is `rails` at 6.0.0
            open_remediation_merge_request('dependency-management/rails-6.x')
          end

          it 'leaves the occurrence out of the batch' do
            stub_finders_by_severity(critical: [lock_critical], high: [lock_high_first])

            execute

            expect(submitted.first.dependency_names).to eq(%w[nokogiri])
          end
        end

        context 'when a batch merge request is open for a lockfile' do
          let(:configuration) { { 'batch_updates' => true, 'open_merge_requests_limit' => 2 } }

          before do
            open_remediation_merge_request(batch_ref('Gemfile.lock'))
          end

          it 'neither submits that lockfile again nor gives it a new slot', :aggregate_failures do
            stub_finders_by_severity(critical: [lock_critical], high: [other_lock])

            expect { execute }
              .to trigger_internal_events('trigger_dependency_management_auto_remediation_request')
              .with(project: project, additional_properties: { purl_type: 'gem' })
              .once

            expect(submitted.map(&:source_ref)).to include(batch_ref('api/Gemfile.lock'))
          end
        end

        context 'when an open batch merge request covers some of its lockfile' do
          def batch_merge_request
            project.merge_requests.find_by!(source_branch: batch_ref('Gemfile.lock'))
          end

          def stub_conflict_state(conflicted:)
            merge_request = batch_merge_request
            finder = instance_double(DependencyManagement::SecurityUpdate::OpenRemediationsFinder,
              execute: [merge_request])
            allow(DependencyManagement::SecurityUpdate::OpenRemediationsFinder)
              .to receive(:new).with(project: project).and_return(finder)
            allow(merge_request).to receive_messages(source_branch_exists?: true,
              target_branch_exists?: true, source_branch_sha: 'source-sha', target_branch_sha: 'target-sha')
            conflict_check = instance_double(MergeRequests::Mergeability::CheckConflictStatusService,
              execute: Gitlab::MergeRequests::Mergeability::CheckResult.public_send(conflicted ? :failed : :success))
            allow(MergeRequests::Mergeability::CheckConflictStatusService)
              .to receive(:new).with(merge_request: merge_request, params: {}).and_return(conflict_check)
          end

          before do
            open_batch_merge_request('Gemfile.lock', linked: [critical_vuln])
          end

          it 'refreshes at once for an occurrence it does not cover, without reading the cooldown',
            :aggregate_failures do
            expect(DependencyManagement::SecurityUpdate::RefreshCooldown).not_to receive(:elapsed?)
            stub_finders_by_severity(critical: [lock_critical], high: [lock_high_first])

            execute

            expect(submitted.map(&:dependency_names)).to eq([%w[rails nokogiri]])
          end

          it 'logs the occurrences it does not cover' do
            stub_finders_by_severity(critical: [lock_critical], high: [lock_high_first])
            allow(Gitlab::AppLogger).to receive(:info)

            execute

            expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
              'message' => 'DependencyManagement: refreshing a batch merge request for new findings',
              'merge_request_iid' => batch_merge_request.iid, 'occurrence_ids' => [lock_high_first.id]
            ))
          end

          it 'tracks a refresh for a new finding' do
            stub_finders_by_severity(critical: [lock_critical], high: [lock_high_first])

            expect { execute }
              .to trigger_internal_events('refresh_dependency_management_batch_merge_request')
              .with(project: project, additional_properties: { label: 'new_finding', value: batch_merge_request.id })
              .and increment_usage_metrics(
                'counts.count_total_refresh_dependency_management_batch_merge_request_monthly',
                'counts.count_total_refresh_dependency_management_batch_merge_request_weekly',
                'counts.count_total_refresh_dependency_management_batch_merge_request'
              )
          end

          it 'waits for the cooldown when it covers every occurrence' do
            allow(DependencyManagement::SecurityUpdate::RefreshCooldown).to receive(:elapsed?).and_return(false)
            stub_finders_by_severity(critical: [lock_critical])

            execute

            expect(submitted).to be_empty
          end

          context 'when a maintainer closed the version an uncovered occurrence was offered' do
            before do
              create(:dependency_management_remediation, :dismissed,
                project: project,
                purl_type: lock_high_first.purl_type,
                package_name: lock_high_first.component_name,
                input_file_path: lock_high_first.input_file_path,
                current_version: lock_high_first.version)
              allow(DependencyManagement::SecurityUpdate::RefreshCooldown).to receive(:elapsed?).and_return(false)
            end

            it 'starts no refresh for it' do
              stub_finders_by_severity(critical: [lock_critical], high: [lock_high_first])

              execute

              expect(submitted).to be_empty
            end

            it 'still refreshes at once for another occurrence it does not cover' do
              new_finding = lock_high_second
              stub_finders_by_severity(critical: [lock_critical], high: [lock_high_first, new_finding])
              allow(Gitlab::AppLogger).to receive(:info)

              execute

              expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
                'message' => 'DependencyManagement: refreshing a batch merge request for new findings',
                'occurrence_ids' => [new_finding.id]
              ))
            end
          end

          it 'tracks no error when a refresh covers every occurrence' do
            allow(DependencyManagement::SecurityUpdate::RefreshCooldown).to receive(:elapsed?).and_return(true)
            stub_finders_by_severity(critical: [lock_critical])
            expect(Gitlab::ErrorTracking).not_to receive(:track_exception)

            execute

            expect(submitted.size).to eq(1)
          end

          it 'tries a held cooldown refresh again on the next run' do
            stub_finders_by_severity(critical: [lock_critical])
            allow(update_service).to receive(:execute) do |request|
              submitted << request
              ServiceResponse.error(message: 'held', reason: :history_unchecked)
            end
            execute

            described_class.new(project: project).execute

            expect(submitted.size).to eq(2)
          end

          it 'tracks a refresh the cooldown allowed' do
            allow(DependencyManagement::SecurityUpdate::RefreshCooldown).to receive(:elapsed?).and_return(true)
            stub_finders_by_severity(critical: [lock_critical])

            expect { execute }
              .to trigger_internal_events('refresh_dependency_management_batch_merge_request')
              .with(project: project, additional_properties: { label: 'cooldown', value: batch_merge_request.id })
          end

          it 'tracks a cooldown refresh for a finding it does not cover that an earlier refresh attempted' do
            stub_finders_by_severity(critical: [lock_critical], high: [lock_high_first])
            execute
            DependencyManagement::SecurityUpdate::WorkloadInFlight.release(project, batch_ref('Gemfile.lock'))
            allow(DependencyManagement::SecurityUpdate::RefreshCooldown).to receive(:elapsed?).and_return(true)

            expect { described_class.new(project: project).execute }
              .to trigger_internal_events('refresh_dependency_management_batch_merge_request')
              .with(project: project, additional_properties: { label: 'cooldown', value: batch_merge_request.id })
          end

          context 'when a refresh is held or fails' do
            using RSpec::Parameterized::TableSyntax

            where(:outcome, :reason) do
              'held'   | :human_owned
              'failed' | nil
            end

            with_them do
              it 'tracks no refresh' do
                allow(update_service).to receive(:execute)
                  .and_return(ServiceResponse.error(message: outcome, reason: reason))
                stub_finders_by_severity(critical: [lock_critical], high: [lock_high_first])

                expect { execute }.not_to trigger_internal_events('refresh_dependency_management_batch_merge_request')
              end
            end
          end

          context 'when a refresh is held' do
            using RSpec::Parameterized::TableSyntax

            where(:reason, :uncovered_finding, :service_account_gone_when_held, :edits) do
              :human_owned         | true  | false | 1
              :human_owned         | false | false | 0
              :history_unchecked   | true  | false | 1
              :branch_not_writable | true  | false | 0
              :human_owned         | true  | true  | 0
            end

            with_them do
              before do
                allow(update_service).to receive(:execute)
                  .and_return(ServiceResponse.error(message: 'held', reason: reason))
                allow(DependencyManagement::SecurityUpdate::RefreshCooldown).to receive(:elapsed?).and_return(true)
                # Stubbed so a run whose account is gone by the hold still finds the merge request.
                finder = instance_double(DependencyManagement::SecurityUpdate::OpenRemediationsFinder,
                  execute: [batch_merge_request])
                allow(DependencyManagement::SecurityUpdate::OpenRemediationsFinder)
                  .to receive(:new).with(project: project).and_return(finder)
                allow(project).to receive(:dependency_management_service_account)
                  .and_return(service_account_gone_when_held ? nil : service_account)
                stub_finders_by_severity(critical: [lock_critical], high: uncovered_finding ? [lock_high_first] : [])
              end

              it 'notes a waiting finding only on a hold that posts a note, for a finding it does not cover',
                :aggregate_failures do
                allow(DependencyManagement::SecurityUpdate::PausedRefreshNote).to receive(:note_waiting_finding)
                expect(Gitlab::AppLogger).not_to receive(:error)

                execute

                expect(DependencyManagement::SecurityUpdate::PausedRefreshNote)
                  .to have_received(:note_waiting_finding).exactly(edits).times
                expect(DependencyManagement::SecurityUpdate::PausedRefreshNote).to have_received(:note_waiting_finding)
                  .with(merge_request: batch_merge_request, author: service_account, reason: reason)
                  .exactly(edits).times
              end
            end

            it 'still notes a waiting finding that an earlier refresh attempted', :aggregate_failures do
              stub_finders_by_severity(critical: [lock_critical], high: [lock_high_first])
              execute
              DependencyManagement::SecurityUpdate::WorkloadInFlight.release(project, batch_ref('Gemfile.lock'))
              allow(update_service).to receive(:execute)
                .and_return(ServiceResponse.error(message: 'held', reason: :human_owned))
              allow(DependencyManagement::SecurityUpdate::RefreshCooldown).to receive(:elapsed?).and_return(true)
              allow(DependencyManagement::SecurityUpdate::PausedRefreshNote).to receive(:note_waiting_finding)

              described_class.new(project: project).execute

              expect(DependencyManagement::SecurityUpdate::PausedRefreshNote)
                .to have_received(:note_waiting_finding).once
              expect(DependencyManagement::SecurityUpdate::PausedRefreshNote).to have_received(:note_waiting_finding)
                .with(merge_request: batch_merge_request, author: service_account, reason: :human_owned).once
            end
          end

          it 'refreshes once when two runs come seconds apart' do
            stub_finders_by_severity(critical: [lock_critical], high: [lock_high_first])
            described_class.new(project: project).execute
            expect(DependencyManagement::SecurityUpdate::RefreshCooldown).not_to receive(:elapsed?)

            described_class.new(project: project).execute

            expect(submitted.size).to eq(1)
          end

          it 'still refreshes for new findings when Redis fails to read or record the attempts', :aggregate_failures do
            stub_finders_by_severity(critical: [lock_critical], high: [lock_high_first])
            Gitlab::Redis::SharedState.with do |redis|
              allow(redis).to receive(:smembers).and_raise(Redis::CannotConnectError)
              allow(redis).to receive(:multi).and_raise(Redis::CannotConnectError)
            end
            expect(Gitlab::ErrorTracking).to receive(:track_exception)
              .with(an_instance_of(Redis::CannotConnectError), hash_including(:merge_request_iid)).twice

            execute

            expect(submitted.map(&:source_ref)).to eq([batch_ref('Gemfile.lock')])
          end

          context 'when a workload started for new findings wrote no links' do
            def run_and_fail_workload
              described_class.new(project: project).execute
              DependencyManagement::SecurityUpdate::WorkloadInFlight.release(project, batch_ref('Gemfile.lock'))
            end

            before do
              stub_finders_by_severity(critical: [lock_critical], high: [lock_high_first])
            end

            it 'waits for the cooldown before refreshing for those findings again' do
              run_and_fail_workload

              described_class.new(project: project).execute

              expect(submitted.size).to eq(1)
            end

            it 'keeps the attempts for the refresh cooldown period' do
              run_and_fail_workload

              ttl = Gitlab::Redis::SharedState.with do |redis|
                redis.ttl("#{described_class::ATTEMPTED_OCCURRENCES_KEY_PREFIX}:#{batch_merge_request.id}")
              end

              expect(ttl).to be_within(5).of(DependencyManagement::SecurityUpdate::RefreshCooldown::PERIOD.to_i)
            end

            it 'starts the refresh cooldown for its whole period' do
              run_and_fail_workload

              ttl = Gitlab::Redis::SharedState.with do |redis|
                redis.ttl("#{DependencyManagement::SecurityUpdate::RefreshCooldown::KEY_PREFIX}:#{batch_merge_request.id}")
              end

              expect(ttl).to be_within(5).of(DependencyManagement::SecurityUpdate::RefreshCooldown::PERIOD.to_i)
            end

            it 'still refreshes at once for a new finding, without reading the cooldown', :aggregate_failures do
              run_and_fail_workload
              new_finding = lock_high_second
              stub_finders_by_severity(critical: [lock_critical], high: [lock_high_first, new_finding])
              expect(DependencyManagement::SecurityUpdate::RefreshCooldown).not_to receive(:elapsed?)
              allow(Gitlab::AppLogger).to receive(:info)

              described_class.new(project: project).execute

              expect(submitted.size).to eq(2)
              expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
                'message' => 'DependencyManagement: refreshing a batch merge request for new findings',
                'occurrence_ids' => [new_finding.id]
              ))
            end

            context 'when the batch merge request is conflicted' do
              before do
                stub_conflict_state(conflicted: true)
              end

              it 'holds its branch head, so the conflict path does not refresh it again' do
                run_and_fail_workload

                described_class.new(project: project).execute

                expect(submitted.size).to eq(1)
              end
            end
          end

          context 'when a refresh for new findings started no workload' do
            using RSpec::Parameterized::TableSyntax

            before do
              stub_finders_by_severity(critical: [lock_critical], high: [lock_high_first])
            end

            where(:outcome, :first_refresh) do
              'a Gitaly error' | ->(_) { raise Gitlab::Git::CommandError, 'boom' }
              'a plain error'  | ->(_) { ServiceResponse.error(message: 'boom') }
            end

            with_them do
              it 'waits for the cooldown before refreshing for those findings again' do
                refresh_succeeds_after(first_refresh)
                execute

                described_class.new(project: project).execute

                expect(update_service).to have_received(:execute).once
              end
            end

            context 'when the refresh is skipped' do
              where(:reason, :attempts) do
                :history_unchecked   | 2
                :branch_not_writable | 1
              end

              with_them do
                it 'tries again on the next run only after a hold' do
                  allow(update_service).to receive(:execute) do |request|
                    submitted << request
                    ServiceResponse.error(message: 'skipped', reason: reason)
                  end
                  execute

                  described_class.new(project: project).execute

                  expect(submitted.size).to eq(attempts)
                end
              end

              it 'waits for the short window after a hold that cannot end on its own' do
                allow(update_service).to receive(:execute) do |request|
                  submitted << request
                  ServiceResponse.error(message: 'skipped', reason: :human_owned, payload: { lasting_hold: true })
                end
                execute

                described_class.new(project: project).execute

                expect(submitted.size).to eq(1)
              end

              it 'refreshes on the first run after the short window' do
                allow(update_service).to receive(:execute) do |request|
                  submitted << request
                  ServiceResponse.error(message: 'skipped', reason: :human_owned, payload: { lasting_hold: true })
                end
                execute
                let_time_pass(15.minutes)

                described_class.new(project: project).execute

                expect(submitted.size).to eq(2)
              end
            end

            context 'when reading its branch head raises a Gitaly error' do
              def stub_branch_head_error
                batch_merge_request.tap do |merge_request|
                  finder = instance_double(DependencyManagement::SecurityUpdate::OpenRemediationsFinder,
                    execute: [merge_request])
                  allow(DependencyManagement::SecurityUpdate::OpenRemediationsFinder)
                    .to receive(:new).with(project: project).and_return(finder)
                  allow(merge_request).to receive(:source_branch_sha).and_raise(Gitlab::Git::ResourceExhaustedError)
                end
              end

              it 'releases the claim' do
                stub_branch_head_error

                execute

                expect(DependencyManagement::SecurityUpdate::WorkloadInFlight.source_refs(project)).to be_empty
              end

              it 'waits for the cooldown before refreshing for those findings again' do
                merge_request = stub_branch_head_error
                execute
                allow(merge_request).to receive(:source_branch_sha).and_call_original

                described_class.new(project: project).execute

                expect(submitted).to be_empty
              end
            end
          end

          it 'leaves the batch branch out of the single-dependency refresh' do
            allow(DependencyManagement::SecurityUpdate::RefreshCooldown).to receive(:elapsed?).and_return(true)
            stub_finders_by_severity(critical: [lock_critical])

            execute

            expect(submitted.grep(DependencyManagement::SecurityUpdate::Request)).to be_empty
          end

          context 'when its workload is in flight' do
            before do
              DependencyManagement::SecurityUpdate::WorkloadInFlight.claim(project, batch_ref('Gemfile.lock'))
            end

            it 'neither refreshes it nor reads its cooldown', :aggregate_failures do
              expect(DependencyManagement::SecurityUpdate::RefreshCooldown).not_to receive(:elapsed?)
              stub_finders_by_severity(critical: [lock_critical])

              execute

              expect(submitted).to be_empty
            end
          end

          context 'when its last workload failed' do
            before do
              DependencyManagement::SecurityUpdate::WorkloadInFlight.back_off(project, batch_ref('Gemfile.lock'))
            end

            it 'neither refreshes it nor reads its cooldown', :aggregate_failures do
              expect(DependencyManagement::SecurityUpdate::RefreshCooldown).not_to receive(:elapsed?)
              stub_finders_by_severity(critical: [lock_critical], high: [lock_high_first])

              execute

              expect(submitted).to be_empty
            end

            it 'still refreshes the batch merge request of another lockfile' do
              open_batch_merge_request('api/Gemfile.lock')
              stub_finders_by_severity(critical: [lock_critical], high: [lock_high_first, other_lock])

              execute

              expect(submitted.map(&:source_ref)).to eq([batch_ref('api/Gemfile.lock')])
            end

            it 'counts the back-off in the run log' do
              stub_finders_by_severity(critical: [lock_critical], high: [lock_high_first])
              allow(Gitlab::AppLogger).to receive(:info)

              execute

              expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
                'message' => 'DependencyManagement: batched scheduler run', 'refreshed_lockfiles' => 0,
                'refresh_backed_off_lockfiles' => 1
              ))
            end
          end

          context 'when another run claims the branch after this run read the workloads in flight' do
            before do
              DependencyManagement::SecurityUpdate::WorkloadInFlight.claim(project, batch_ref('Gemfile.lock'))
              allow(DependencyManagement::SecurityUpdate::WorkloadInFlight).to receive(:source_refs).and_return([])
            end

            it 'neither refreshes it nor logs a refresh', :aggregate_failures do
              stub_finders_by_severity(critical: [lock_critical], high: [lock_high_first])
              allow(Gitlab::AppLogger).to receive(:info)

              execute

              expect(submitted).to be_empty
              expect(Gitlab::AppLogger).not_to have_received(:info).with(hash_including(
                'message' => 'DependencyManagement: refreshing a batch merge request for new findings'
              ))
            end

            it 'counts the lost claim in the run log' do
              stub_finders_by_severity(critical: [lock_critical], high: [lock_high_first])
              allow(Gitlab::AppLogger).to receive(:info)

              execute

              expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
                'message' => 'DependencyManagement: batched scheduler run', 'refreshed_lockfiles' => 0,
                'refresh_in_flight_lockfiles' => 0, 'refresh_claim_lost_lockfiles' => 1
              ))
            end

            it 'records no attempt, so it refreshes at once when the branch is free again' do
              stub_finders_by_severity(critical: [lock_critical], high: [lock_high_first])
              DependencyManagement::SecurityUpdate::RefreshCooldown.start(batch_merge_request)
              execute
              DependencyManagement::SecurityUpdate::WorkloadInFlight.release(project, batch_ref('Gemfile.lock'))

              described_class.new(project: project).execute

              expect(submitted.size).to eq(1)
            end
          end

          context 'when it covers every occurrence' do
            using RSpec::Parameterized::TableSyntax

            where(:cooldown_elapsed, :conflicted, :refreshed) do
              true  | false | true
              false | true  | true
              false | false | false
            end

            with_them do
              before do
                stub_conflict_state(conflicted: conflicted)
                allow(DependencyManagement::SecurityUpdate::RefreshCooldown)
                  .to receive(:elapsed?).and_return(cooldown_elapsed)
                stub_finders_by_severity(critical: [lock_critical])
              end

              it 'refreshes once the cooldown elapsed or the conflict path is due' do
                execute

                expect(submitted.map(&:source_ref)).to eq(refreshed ? [batch_ref('Gemfile.lock')] : [])
              end
            end
          end
        end

        context 'when batch merge requests are open for two lockfiles' do
          before do
            open_batch_merge_request('Gemfile.lock')
            open_batch_merge_request('api/Gemfile.lock')
            stub_finders_by_severity(critical: [lock_critical], high: [other_lock])
          end

          it 'releases the claim of a batch the refresh leaves alone and refreshes the next', :aggregate_failures do
            refresh_succeeds_after(->(_) { ServiceResponse.error(message: 'held', reason: :human_owned) })
            expect(Gitlab::AppLogger).not_to receive(:error)

            execute

            expect(submitted.map(&:source_ref)).to eq([batch_ref('api/Gemfile.lock')])
            expect(DependencyManagement::SecurityUpdate::WorkloadInFlight.source_refs(project))
              .to eq([batch_ref('api/Gemfile.lock')])
          end

          it 'logs a refresh that fails, and still refreshes the next', :aggregate_failures do
            refresh_succeeds_after(->(_) { ServiceResponse.error(message: 'boom') })

            expect(Gitlab::AppLogger).to receive(:error).with(hash_including(
              'message' => 'DependencyManagement: failed to refresh a batch merge request',
              'source_branch' => batch_ref('Gemfile.lock')
            ))

            execute

            expect(submitted.map(&:source_ref)).to eq([batch_ref('api/Gemfile.lock')])
          end

          it 'tracks a Gitaly error, releases its claim, and still refreshes the next', :aggregate_failures do
            refresh_succeeds_after(->(_) { raise Gitlab::Git::CommandError, 'boom' })
            expect(Gitlab::ErrorTracking).to receive(:track_exception)
              .with(an_instance_of(Gitlab::Git::CommandError), hash_including(:merge_request_iid))

            execute

            expect(submitted.map(&:source_ref)).to eq([batch_ref('api/Gemfile.lock')])
            expect(DependencyManagement::SecurityUpdate::WorkloadInFlight.source_refs(project))
              .to eq([batch_ref('api/Gemfile.lock')])
          end

          it 'counts a Gitaly error as a failed refresh in the run log' do
            refresh_succeeds_after(->(_) { raise Gitlab::Git::CommandError, 'boom' })
            allow(Gitlab::AppLogger).to receive(:info)

            execute

            expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
              'message' => 'DependencyManagement: batched scheduler run', 'refreshed_lockfiles' => 1,
              'refresh_held_lockfiles' => 0, 'refresh_failed_lockfiles' => 1
            ))
          end

          context 'when a refresh responds with an error' do
            using RSpec::Parameterized::TableSyntax

            where(:reason, :held, :failed) do
              :human_owned | 1 | 0
              nil          | 0 | 1
            end

            with_them do
              it 'counts the refresh in the run log as held or failed' do
                refresh_succeeds_after(->(_) { ServiceResponse.error(message: 'boom', reason: reason) })
                allow(Gitlab::AppLogger).to receive(:info)

                execute

                expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
                  'message' => 'DependencyManagement: batched scheduler run', 'refreshed_lockfiles' => 1,
                  'refresh_held_lockfiles' => held, 'refresh_failed_lockfiles' => failed
                ))
              end
            end
          end

          context 'when a refresh fails for the whole project' do
            using RSpec::Parameterized::TableSyntax

            where(:reason) do
              %i[invalid_repository_config merge_requests_disabled]
            end

            with_them do
              it 'stops refreshing and submits no new lockfile', :aggregate_failures do
                web_lock = make_occurrence(component_name: 'sinatra', vulns: [make_vuln],
                  input_file_path: 'web/Gemfile.lock')
                stub_finders_by_severity(critical: [lock_critical], high: [other_lock, web_lock])

                expect(update_service).to receive(:execute).once
                  .with(having_attributes(source_ref: batch_ref('Gemfile.lock')))
                  .and_return(ServiceResponse.error(message: 'Failed', reason: reason))

                execute

                expect(submitted).to be_empty
              end

              it 'logs the run with the batches refreshed before the stop' do
                allow(update_service).to receive(:execute)
                  .and_return(ServiceResponse.success, ServiceResponse.error(message: 'Failed', reason: reason))
                allow(Gitlab::AppLogger).to receive(:info)

                execute

                expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
                  'message' => 'DependencyManagement: batched scheduler run', 'refreshed_lockfiles' => 1
                ))
              end
            end
          end
        end

        context 'when an open batch merge request refreshes beside new lockfiles' do
          let(:configuration) { { 'batch_updates' => true, 'open_merge_requests_limit' => 2 } }

          before do
            open_batch_merge_request('Gemfile.lock')
          end

          it 'fires no event for the refresh and counts it against no slot', :aggregate_failures do
            web_lock = make_occurrence(component_name: 'sinatra', vulns: [make_vuln],
              input_file_path: 'web/Gemfile.lock')
            stub_finders_by_severity(critical: [lock_critical], high: [other_lock, web_lock])

            expect { execute }
              .to trigger_internal_events('trigger_dependency_management_auto_remediation_request')
              .with(project: project, additional_properties: { purl_type: 'gem' })
              .once

            expect(submitted.map(&:source_ref)).to eq([batch_ref('Gemfile.lock'), batch_ref('api/Gemfile.lock')])
          end

          it 'reads the claimed branches once' do
            stub_finders_by_severity(critical: [lock_critical], high: [other_lock])

            expect(DependencyManagement::SecurityUpdate::WorkloadInFlight)
              .to receive(:source_refs).once.and_call_original

            execute
          end
        end

        context 'when open batch merge requests take every slot' do
          let(:configuration) { { 'batch_updates' => true, 'open_merge_requests_limit' => 1 } }

          it 'still refreshes the open batch and submits no new lockfile' do
            open_batch_merge_request('Gemfile.lock')
            stub_finders_by_severity(critical: [lock_critical], high: [other_lock])

            execute

            expect(submitted.map(&:source_ref)).to eq([batch_ref('Gemfile.lock')])
          end

          it 'scans only the package manager of the open batch merge request', :aggregate_failures do
            open_remediation_merge_request(DependencyManagement::SecurityUpdate::BatchRequest.source_ref_for('npm',
              'package-lock.json'))
            stub_finders_by_severity(critical: [lock_critical])

            execute

            expect(DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder)
              .to have_received(:new).with(hash_including(package_manager: 'npm')).at_least(:once)
            expect(DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder)
              .not_to have_received(:new).with(hash_including(package_manager: 'bundler'))
          end

          context 'when the open batch is full' do
            let(:configuration) do
              { 'batch_updates' => true, 'open_merge_requests_limit' => 1, 'max_updates_per_batch' => 1 }
            end

            it 'stops the scan once the open batch is full', :aggregate_failures do
              open_batch_merge_request('Gemfile.lock')
              stub_finders_by_severity(critical: [lock_critical], high: [lock_high_first])

              execute

              expect(submitted.map(&:dependency_names)).to eq([%w[rails]])
              expect(DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder)
                .to have_received(:new).with(hash_including(severity_level: :critical))
              expect(DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder)
                .not_to have_received(:new).with(hash_including(severity_level: :high))
            end
          end

          context 'when the open batch of an earlier package manager is not full' do
            let(:configuration) do
              { 'batch_updates' => true, 'open_merge_requests_limit' => 2, 'max_updates_per_batch' => 2 }
            end

            before do
              open_batch_merge_request('Gemfile.lock')
              open_remediation_merge_request(DependencyManagement::SecurityUpdate::BatchRequest.source_ref_for('npm',
                'package-lock.json'))
              stub_finders_by_severity(critical: [lock_critical])
            end

            it 'skips a package manager with no open batch merge request', :aggregate_failures do
              execute

              expect(DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder)
                .to have_received(:new).with(hash_including(package_manager: 'npm')).at_least(:once)
              expect(DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder)
                .not_to have_received(:new).with(hash_including(package_manager: 'maven'))
            end

            it 'stops the scan of a later package manager once its open batch is full', :aggregate_failures do
              npm_occurrences = %w[lodash axios].map do |name|
                make_occurrence(component_name: name, vulns: [make_vuln(severity: :critical)], package_manager: 'npm',
                  purl_type: 'npm', input_file_path: 'package-lock.json')
              end
              npm_finder = instance_double(DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder)
              allow(DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder).to receive(:new)
                .with(project: project, package_manager: 'npm', severity_level: :critical).and_return(npm_finder)
              allow(npm_finder).to receive(:execute_in_batches).and_yield(npm_occurrences)

              execute

              expect(DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder)
                .to have_received(:new).with(project: project, package_manager: 'npm', severity_level: :critical)
              expect(DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder)
                .not_to have_received(:new).with(hash_including(package_manager: 'npm', severity_level: :high))
            end
          end
        end

        context 'with an open batch whose lockfile has no findings left' do
          using RSpec::Parameterized::TableSyntax

          # Provisioned by the project, as TrackClosedMrWorker looks the service account up from the project.
          let(:service_account) do
            create(:user, :service_account,
              name: DependencyManagement::ProvisionServiceAccountService::SERVICE_ACCOUNT_NAME,
              provisioned_by_project: project)
          end

          def emptied_batch
            project.merge_requests.find_by!(source_branch: batch_ref('api/Gemfile.lock'))
          end

          def open_emptied_batch
            open_batch_merge_request('api/Gemfile.lock')
          end

          def mark_first_found(merge_request, time)
            marks = DependencyManagement::SecurityUpdate::EmptiedBatchMarks
            marks.replace(project, marks.first_found(project).merge(merge_request.id => time))
          end

          def mark_emptied_by_earlier_run
            mark_first_found(emptied_batch, 1.hour.ago)
          end

          def run_at(time)
            travel_to(time) { described_class.new(project: project).execute }
          end

          def stub_lockfile_findings(findings)
            return if findings == :none

            occurrences = [other_lock]

            case findings
            when :covered_by_single_merge_request
              open_remediation_merge_request("dependency-management/#{other_lock.component_name}-6.x")
            when :dismissed_row
              create(:dependency_management_remediation, :dismissed,
                project: project,
                purl_type: other_lock.purl_type,
                package_name: other_lock.component_name,
                input_file_path: other_lock.input_file_path,
                current_version: other_lock.version)
            when :beyond_the_cap
              trigger.configuration.update!(
                configuration: wrap_auto_remediation(configuration.merge('max_updates_per_batch' => 1)))
              occurrences << make_occurrence(component_name: 'sinatra', vulns: [make_vuln],
                input_file_path: 'api/Gemfile.lock')
            end

            stub_finders_by_severity(critical: [lock_critical], high: occurrences)
          end

          before do
            open_emptied_batch
            mark_emptied_by_earlier_run
            stub_finders_by_severity(critical: [lock_critical])
          end

          it 'closes it as the service account, with the note', :aggregate_failures do
            execute

            batch = emptied_batch
            expect(batch).to be_closed
            expect(batch.metrics.latest_closed_by).to eq(service_account)
            expect(batch.notes.user).to contain_exactly(have_attributes(
              author: service_account,
              note: s_('DependencyManagement|GitLab closed this merge request because this lockfile has no ' \
                'vulnerabilities left for auto-remediation to fix. GitLab fixes a vulnerability that is not ' \
                'dismissed or resolved, has a fix available, and is at or above the severity threshold. If GitLab ' \
                'finds one, it opens a new merge request. To keep this merge request, reopen it.')
            ))
          end

          it 'leaves its remediation rows undismissed', :aggregate_failures do
            batch = emptied_batch
            remediation = create(:dependency_management_remediation, project: project, merge_request: batch)
            execute
            # No repository here, so branch existence is asserted rather than created.
            allow_next_found_instance_of(MergeRequest) do |merge_request|
              allow(merge_request).to receive(:source_branch_exists?).and_return(true)
            end

            consume_event(subscriber: DependencyManagement::SecurityUpdate::TrackClosedMrWorker,
              event: MergeRequests::ClosedEvent.new(data: { merge_request_id: batch.id }))

            expect(batch.reload).to be_closed
            expect(remediation.reload).to be_open
          end

          where(:findings, :closed) do
            :none                            | true
            :covered_by_single_merge_request | false
            :dismissed_row                   | false
            :beyond_the_cap                  | false
          end

          with_them do
            it 'closes it only when its lockfile has no remediable finding' do
              stub_lockfile_findings(findings)

              execute

              expect(emptied_batch.closed?).to eq(closed)
            end
          end

          it 'leaves it open at the open merge request limit while its lockfile has a finding' do
            trigger.configuration.update!(
              configuration: wrap_auto_remediation(configuration.merge('open_merge_requests_limit' => 0)))
            stub_finders_by_severity(critical: [lock_critical], high: [other_lock])

            execute

            expect(emptied_batch).to be_opened
          end

          it 'leaves it open while its workload is in flight, and closes it on the next run', :aggregate_failures do
            DependencyManagement::SecurityUpdate::WorkloadInFlight.claim(project, batch_ref('api/Gemfile.lock'))
            execute
            expect(emptied_batch).to be_opened

            DependencyManagement::SecurityUpdate::WorkloadInFlight.release(project, batch_ref('api/Gemfile.lock'))
            described_class.new(project: project).execute

            expect(emptied_batch).to be_closed
          end

          it 'leaves it open when a workload claims its branch during the run' do
            allow(DependencyManagement::SecurityUpdate::WorkloadInFlight).to receive(:claim).and_call_original
            allow(DependencyManagement::SecurityUpdate::WorkloadInFlight).to receive(:claim)
              .with(project, batch_ref('api/Gemfile.lock')).and_return(false)

            execute

            expect(emptied_batch).to be_opened
          end

          it 'releases its branch after the close' do
            execute

            expect(DependencyManagement::SecurityUpdate::WorkloadInFlight.source_refs(project))
              .not_to include(batch_ref('api/Gemfile.lock'))
          end

          it 'releases its branch when a shutdown interrupts the close', :aggregate_failures do
            allow_next_instance_of(MergeRequests::CloseService) do |service|
              allow(service).to receive(:execute).and_raise(Sidekiq::Shutdown)
            end

            expect { execute }.to raise_error(Sidekiq::Shutdown)

            expect(DependencyManagement::SecurityUpdate::WorkloadInFlight.source_refs(project))
              .not_to include(batch_ref('api/Gemfile.lock'))
          end

          it 'posts no note and counts no close when a person closes it during the run', :aggregate_failures do
            person = create(:user, developer_of: project)
            close_as_person = MergeRequests::CloseService.new(project: project, current_user: person)
            workload_in_flight = DependencyManagement::SecurityUpdate::WorkloadInFlight
            allow(workload_in_flight).to receive(:claim).and_wrap_original do |original, *args|
              close_as_person.execute(emptied_batch) if args.last == batch_ref('api/Gemfile.lock')
              original.call(*args)
            end
            allow(Gitlab::AppLogger).to receive(:info)

            execute

            expect(emptied_batch.metrics.latest_closed_by).to eq(person)
            expect(emptied_batch.notes.user).to be_empty
            expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
              'message' => 'DependencyManagement: batched scheduler run', 'closed_lockfiles' => 0
            ))
            expect(Gitlab::AppLogger).not_to have_received(:info).with(hash_including(
              'message' => 'DependencyManagement: closed a batch merge request whose lockfile has no findings left'
            ))
          end

          it 'posts no note and counts no close when a person closes it just before GitLab does', :aggregate_failures do
            close_as_person = MergeRequests::CloseService.new(
              project: project, current_user: create(:user, developer_of: project))
            allow_next_instance_of(MergeRequests::CloseService) do |service|
              allow(service).to receive(:execute).and_wrap_original do |original, merge_request|
                close_as_person.execute(emptied_batch)
                original.call(merge_request)
              end
            end
            allow(Gitlab::AppLogger).to receive(:info)

            execute

            expect(emptied_batch).to be_closed
            expect(emptied_batch.notes.user).to be_empty
            expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
              'message' => 'DependencyManagement: batched scheduler run', 'closed_lockfiles' => 0
            ))
            expect(Gitlab::AppLogger).not_to have_received(:info).with(hash_including(
              'message' => 'DependencyManagement: closed a batch merge request whose lockfile has no findings left'
            ))
          end

          it 'closes it after a person closed and reopened it', :aggregate_failures do
            person = create(:user, developer_of: project)
            batch = emptied_batch
            MergeRequests::CloseService.new(project: project, current_user: person).execute(batch)
            # No repository in this context, so branch existence is asserted and there is no diff to reload.
            allow(batch).to receive_messages(source_branch_exists?: true, target_branch_exists?: true, reload_diff: nil)
            MergeRequests::ReopenService.new(project: project, current_user: person).execute(batch)

            execute

            expect(emptied_batch).to be_closed
            expect(emptied_batch.metrics.latest_closed_by).to eq(service_account)
          end

          it 'closes it after the service account closed another batch' do
            other_batch = open_batch_merge_request('web/Gemfile.lock')
            MergeRequests::CloseService.new(project: project, current_user: service_account).execute(other_batch)

            execute

            expect(emptied_batch).to be_closed
          end

          it 'takes no claim on a batch it closed that a person reopened', :aggregate_failures do
            batch = emptied_batch
            MergeRequests::CloseService.new(project: project, current_user: service_account).execute(batch)
            # No repository in this context, so branch existence is asserted and there is no diff to reload.
            allow(batch).to receive_messages(source_branch_exists?: true, target_branch_exists?: true, reload_diff: nil)
            MergeRequests::ReopenService.new(project: project, current_user: create(:user, developer_of: project))
              .execute(batch)
            workload_in_flight = DependencyManagement::SecurityUpdate::WorkloadInFlight
            allow(workload_in_flight).to receive(:claim).and_call_original

            execute

            expect(emptied_batch).to be_opened
            expect(workload_in_flight).not_to have_received(:claim).with(project, batch_ref('api/Gemfile.lock'))
          end

          it 'tracks a close that raises, and still closes the next batch', :aggregate_failures do
            next_batch = open_batch_merge_request('web/Gemfile.lock')
            mark_first_found(next_batch, 1.hour.ago)
            allow_next_instance_of(MergeRequests::CloseService) do |service|
              allow(service).to receive(:execute).and_wrap_original do |original, merge_request|
                raise Gitlab::Git::CommandError, 'boom' if merge_request == emptied_batch

                original.call(merge_request)
              end
            end
            allow(Gitlab::ErrorTracking).to receive(:track_exception)

            execute

            expect(next_batch.reload).to be_closed
            expect(emptied_batch).to be_opened
            expect(Gitlab::ErrorTracking).to have_received(:track_exception).with(
              an_instance_of(Gitlab::Git::CommandError), project_id: project.id, merge_request_iid: emptied_batch.iid
            )
          end

          it 'tracks a failure reading who closed it, and still closes the next batch', :aggregate_failures do
            next_batch = open_batch_merge_request('web/Gemfile.lock')
            mark_first_found(next_batch, 1.hour.ago)
            allow_next_instance_of(MergeRequests::CloseService) do |service|
              allow(service).to receive(:execute).and_wrap_original do |original, merge_request|
                original.call(merge_request).tap do
                  allow(merge_request).to receive(:reload_metrics).and_raise(ActiveRecord::QueryCanceled)
                end
              end
            end
            allow(Gitlab::ErrorTracking).to receive(:track_exception)

            execute

            expect(emptied_batch).to be_closed
            expect(next_batch.reload).to be_closed
            expect(Gitlab::ErrorTracking).to have_received(:track_exception).with(
              an_instance_of(ActiveRecord::QueryCanceled), project_id: project.id, merge_request_iid: emptied_batch.iid
            )
          end

          it 'tracks a raise after it is closed, and still counts it and posts the note', :aggregate_failures do
            allow_next_instance_of(MergeRequests::CloseService) do |service|
              # The first step after the state change, so no closer is recorded in the metrics.
              allow(service).to receive(:create_event).and_raise(StandardError, 'boom')
            end
            allow(Gitlab::ErrorTracking).to receive(:track_exception)
            allow(Gitlab::AppLogger).to receive(:info)

            execute

            expect(emptied_batch).to be_closed
            expect(emptied_batch.notes.user).to contain_exactly(have_attributes(author: service_account))
            expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
              'message' => 'DependencyManagement: batched scheduler run', 'closed_lockfiles' => 1
            ))
            expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
              'message' => 'DependencyManagement: closed a batch merge request whose lockfile has no findings left'
            ))
            expect(Gitlab::ErrorTracking).to have_received(:track_exception).once.with(
              an_instance_of(StandardError), project_id: project.id, merge_request_iid: emptied_batch.iid
            )
          end

          it 'counts the close and posts the note when the merge request has no metrics', :aggregate_failures do
            allow_next_instance_of(MergeRequests::CloseService) do |service|
              allow(service).to receive(:execute).and_wrap_original do |original, merge_request|
                original.call(merge_request).tap { MergeRequest::Metrics.where(merge_request: merge_request).delete_all }
              end
            end
            allow(Gitlab::AppLogger).to receive(:info)

            execute

            expect(emptied_batch).to be_closed
            expect(emptied_batch.notes.user).to contain_exactly(have_attributes(author: service_account))
            expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
              'message' => 'DependencyManagement: batched scheduler run', 'closed_lockfiles' => 1
            ))
          end

          it 'tracks a close that leaves it open, and posts no note', :aggregate_failures do
            allow_next_instance_of(MergeRequests::CloseService) do |service|
              allow(service).to receive(:execute) { |merge_request| merge_request }
            end
            allow(Gitlab::ErrorTracking).to receive(:track_exception)
            allow(Gitlab::AppLogger).to receive(:info)

            execute

            expect(emptied_batch).to be_opened
            expect(emptied_batch.notes.user).to be_empty
            expect(Gitlab::ErrorTracking).to have_received(:track_exception).once.with(
              an_instance_of(ActiveRecord::RecordNotSaved), project_id: project.id, merge_request_iid: emptied_batch.iid
            )
            expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
              'message' => 'DependencyManagement: batched scheduler run', 'closed_lockfiles' => 0
            ))
            expect(Gitlab::AppLogger).not_to have_received(:info).with(hash_including(
              'message' => 'DependencyManagement: closed a batch merge request whose lockfile has no findings left'
            ))
          end

          it 'tracks a note that is not saved, and does not post it again', :aggregate_failures do
            allow_next_instance_of(Notes::CreateService) do |service|
              allow(service).to receive(:execute).and_return(build(:note))
            end
            allow(Gitlab::ErrorTracking).to receive(:track_exception)

            execute
            described_class.new(project: project).execute

            expect(emptied_batch).to be_closed
            expect(emptied_batch.notes.user).to be_empty
            expect(Gitlab::ErrorTracking).to have_received(:track_exception).once.with(
              an_instance_of(ActiveRecord::RecordInvalid), merge_request_id: emptied_batch.id
            )
          end

          it 'counts the close in the run log' do
            allow(Gitlab::AppLogger).to receive(:info)

            execute

            expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
              'message' => 'DependencyManagement: batched scheduler run', 'closed_lockfiles' => 1
            ))
          end

          it 'logs the close with its merge request and branch' do
            allow(Gitlab::AppLogger).to receive(:info)

            execute

            expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
              'message' => 'DependencyManagement: closed a batch merge request whose lockfile has no findings left',
              Labkit::Fields::GL_PROJECT_ID => project.id,
              'merge_request_iid' => emptied_batch.iid, 'source_branch' => batch_ref('api/Gemfile.lock')
            ))
          end

          it 'clears its mark on a run with a finding, so the next empty run only marks it' do
            stub_finders_by_severity(critical: [lock_critical], high: [other_lock])
            execute
            # As the refresh's workload finishing would.
            DependencyManagement::SecurityUpdate::WorkloadInFlight.release(project, batch_ref('api/Gemfile.lock'))
            stub_finders_by_severity(critical: [lock_critical])

            described_class.new(project: project).execute

            expect(emptied_batch).to be_opened
          end

          it 'only marks it when its mark is lost', :aggregate_failures, :freeze_time do
            Gitlab::Redis::SharedState.with { |redis| redis.del("dependency_management:emptied_batches:#{project.id}") }

            execute

            expect(emptied_batch).to be_opened
            expect(DependencyManagement::SecurityUpdate::EmptiedBatchMarks.first_found(project))
              .to eq(emptied_batch.id => Time.current)
          end

          it 'leaves a single-dependency merge request with no findings open', :aggregate_failures do
            single_dependency = open_remediation_merge_request('dependency-management/rack-6.x')

            execute

            expect(single_dependency.reload).to be_opened
            expect(emptied_batch).to be_closed
          end

          context 'when no earlier run found it empty' do
            def mark_emptied_by_earlier_run; end

            def period
              10.minutes
            end

            before do
              stub_application_setting(security_update_scheduler_project_period_in_seconds: period.to_i)
            end

            it 'leaves it open, and closes it on a run one period later', :aggregate_failures do
              start = Time.current

              run_at(start)
              expect(emptied_batch).to be_opened

              run_at(start + period)
              expect(emptied_batch).to be_closed
            end

            it 'leaves it open on a second empty run within the period' do
              start = Time.current

              run_at(start)
              run_at(start + period - 1.second)

              expect(emptied_batch).to be_opened
            end

            it 'keeps its mark when its claim fails on its closing run, and closes it on the next run',
              :aggregate_failures do
              workload_in_flight = DependencyManagement::SecurityUpdate::WorkloadInFlight
              start = Time.current

              run_at(start)
              workload_in_flight.claim(project, batch_ref('api/Gemfile.lock'))
              run_at(start + period)
              expect(emptied_batch).to be_opened

              workload_in_flight.release(project, batch_ref('api/Gemfile.lock'))
              run_at(start + period)
              expect(emptied_batch).to be_closed
            end

            it 'counts it in the run log as emptied, not closed' do
              allow(Gitlab::AppLogger).to receive(:info)

              execute

              expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
                'message' => 'DependencyManagement: batched scheduler run',
                'emptied_lockfiles' => 1,
                'closed_lockfiles' => 0
              ))
            end

            it 'writes no marks while its lockfile has a finding' do
              stub_finders_by_severity(critical: [lock_critical], high: [other_lock])

              expect(DependencyManagement::SecurityUpdate::EmptiedBatchMarks).not_to receive(:replace)

              execute
            end

            context 'when the period is 0' do
              def period
                0.seconds
              end

              it 'leaves it open, with its mark and no note, on a second empty run within five minutes',
                :aggregate_failures do
                start = Time.current

                run_at(start)
                run_at(start + 5.minutes - 1.second)

                expect(emptied_batch).to be_opened
                expect(emptied_batch.notes.user).to be_empty
                expect(DependencyManagement::SecurityUpdate::EmptiedBatchMarks.first_found(project))
                  .to match(emptied_batch.id => be_within(1.second).of(start))
              end

              it 'closes it on a run five minutes later' do
                start = Time.current

                run_at(start)
                run_at(start + 5.minutes)

                expect(emptied_batch).to be_closed
              end
            end
          end

          context 'when a refresh stops the run for the whole project' do
            where(:reason) do
              %i[invalid_repository_config merge_requests_disabled]
            end

            with_them do
              it 'leaves it open' do
                open_batch_merge_request('Gemfile.lock')
                allow(update_service).to receive(:execute)
                  .and_return(ServiceResponse.error(message: 'Failed', reason: reason))

                execute

                expect(emptied_batch).to be_opened
              end
            end
          end

          context 'without a service account' do
            def open_emptied_batch
              create(:merge_request, :opened,
                target_project: project, source_project: project, author: create(:user),
                source_branch: batch_ref('api/Gemfile.lock'), target_branch: 'main', skip_branch_existence_check: true)
            end

            it 'closes nothing' do
              execute

              expect(emptied_batch).to be_opened
            end
          end

          context 'when the project has a repository, so GitLab records the close and the reopen' do
            let_it_be(:project) { create(:project, :repository) }
            let_it_be_with_reload(:profile) do
              create(:security_scan_profile, :dependency_scanning_post_processing,
                namespace: project.namespace,
                projects: [project])
            end

            it 'closes it as the service account, and leaves it open once a person reopens it', :aggregate_failures do
              person = create(:user, developer_of: project)

              execute
              batch = emptied_batch
              expect(batch.resource_state_events.closed).to contain_exactly(have_attributes(user: service_account))

              project.repository.add_branch(person, batch.source_branch, project.default_branch)
              project.repository.add_branch(person, batch.target_branch, project.default_branch)
              MergeRequests::ReopenService.new(project: project, current_user: person).execute(batch)
              # So the reopen, not a missing mark, is what leaves it open.
              mark_first_found(batch, 1.hour.ago)
              described_class.new(project: project).execute

              expect(emptied_batch).to be_opened
              expect(emptied_batch.notes.user.count).to eq(1)
            end
          end
        end

        context 'when the open merge request limit is reached' do
          let(:configuration) { { 'batch_updates' => true, 'open_merge_requests_limit' => 0 } }

          it 'does not scan for occurrences' do
            expect(DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder).not_to receive(:new)

            execute
          end
        end

        context 'when a submission fails' do
          before do
            stub_finders_by_severity(critical: [lock_critical], high: [other_lock])
            allow(update_service).to receive(:execute)
              .and_return(ServiceResponse.error(message: 'Failed'), ServiceResponse.success)
          end

          it 'still submits the other batches, tracking only the one that started', :aggregate_failures do
            expect { execute }
              .to trigger_internal_events('trigger_dependency_management_auto_remediation_request')
              .with(project: project, additional_properties: { purl_type: 'gem' })
              .once

            expect(update_service).to have_received(:execute).twice
          end
        end

        context 'when a submission fails for the whole project' do
          using RSpec::Parameterized::TableSyntax

          where(:reason) do
            %i[invalid_repository_config merge_requests_disabled]
          end

          with_them do
            it 'stops submitting' do
              stub_finders_by_severity(critical: [lock_critical], high: [other_lock])

              expect(update_service).to receive(:execute).once
                .and_return(ServiceResponse.error(message: 'Failed', reason: reason))

              execute
            end
          end
        end

        context 'when a maintainer closed the batch merge request for a lockfile' do
          before do
            use_service_account
            create(:merge_request, :closed, :with_closed_by,
              target_project: project, source_project: project, author: service_account,
              source_branch: batch_ref('Gemfile.lock'), target_branch: 'main',
              skip_branch_existence_check: true, closed_by: create(:user))

            stub_finders_by_severity(critical: [lock_critical], high: [other_lock])
          end

          it 'skips the lockfile on a reschedule run' do
            described_class.new(project: project, skip_dismissed_branches: true).execute

            expect(submitted.map(&:source_ref)).to eq([batch_ref('api/Gemfile.lock')])
          end

          it 'still submits the lockfile on an initial run' do
            execute

            expect(submitted.map(&:source_ref))
              .to contain_exactly(batch_ref('Gemfile.lock'), batch_ref('api/Gemfile.lock'))
          end

          context 'when no slot is left for the dismissed lockfile' do
            let(:configuration) { { 'batch_updates' => true, 'open_merge_requests_limit' => 1 } }

            it 'checks the limit before it looks up the dismissal' do
              stub_finders_by_severity(critical: [other_lock], high: [lock_critical])
              finder = instance_double(DependencyManagement::SecurityUpdate::UserClosedRemediationsFinder)
              allow(DependencyManagement::SecurityUpdate::UserClosedRemediationsFinder).to receive(:new)
                .and_return(finder)
              allow(finder).to receive(:dismissed_branch?).and_return(false)
              expect(finder).not_to receive(:dismissed_branch?).with(batch_ref('Gemfile.lock'))

              described_class.new(project: project, skip_dismissed_branches: true).execute
            end
          end

          context 'with room for only one new lockfile' do
            let(:configuration) { { 'batch_updates' => true, 'open_merge_requests_limit' => 1 } }

            it 'gives the slot to the next lockfile on a reschedule run' do
              described_class.new(project: project, skip_dismissed_branches: true).execute

              expect(submitted.map(&:source_ref)).to eq([batch_ref('api/Gemfile.lock')])
            end
          end
        end

        context 'when the batch updates flag is off' do
          before do
            stub_feature_flags(dependency_management_batch_updates: false)
          end

          it 'keeps the single-dependency flow' do
            stub_finders_by_severity(critical: [lock_critical], high: [lock_high_first])

            execute

            expect(submitted.map(&:class)).to eq([DependencyManagement::SecurityUpdate::Request] * 2)
          end

          it 'neither refreshes an open batch merge request nor opens a single-dependency one for what it covers' do
            batch = open_batch_merge_request('Gemfile.lock', linked: [critical_vuln, vuln_1])
            record_batch_proposal(batch, lock_critical)
            expect(DependencyManagement::SecurityUpdate::RefreshCooldown).not_to receive(:elapsed?)
            stub_finders_by_severity(critical: [lock_critical], high: [lock_high_first])

            execute

            expect(submitted.map(&:source_ref)).to eq(['dependency-management/nokogiri-6.x'])
          end
        end
      end
    end
  end
end
