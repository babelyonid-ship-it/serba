# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DependencyManagement::SecurityUpdate::BatchCreateMergeRequestService,
  feature_category: :dependency_management do
  let_it_be(:organization) { create(:organization) }
  let_it_be(:group) { create(:group, organization: organization) }
  let_it_be(:project) { create(:project, :small_repo, group: group, organization: organization) }
  let_it_be(:rack_vulnerability) { create(:vulnerability, :with_finding, project: project, severity: :high) }
  let_it_be(:rake_vulnerability) { create(:vulnerability, :with_finding, project: project, severity: :medium) }
  let_it_be(:second_rack_vulnerability) { create(:vulnerability, :with_finding, project: project, severity: :low) }

  let_it_be(:rack) do
    component = create(:sbom_component, :bundler, name: 'rack')

    create(:sbom_occurrence, project: project, component: component, package_manager: 'bundler',
      input_file_path: 'Gemfile.lock', component_version: create(:sbom_component_version, component: component,
        version: '2.0.9'))
  end

  let_it_be(:rake) do
    component = create(:sbom_component, :bundler, name: 'rake')

    create(:sbom_occurrence, project: project, component: component, package_manager: 'bundler',
      input_file_path: 'Gemfile.lock', component_version: create(:sbom_component_version, component: component,
        version: '12.3.2'))
  end

  let(:pipeline) { create(:ci_pipeline, :success, project: project, sha: project.repository.commit.sha) }
  let(:build) { create(:ci_build, :success, pipeline: pipeline) }
  let(:source_branch_name) { DependencyManagement::SecurityUpdate::BatchRequest.source_ref_for('bundler', 'Gemfile.lock') }

  let(:raw_remediations) do
    [[rack, rack_vulnerability], [rake, rake_vulnerability], [rack, second_rack_vulnerability]]
      .map { |occurrence, vuln| { occurrence_id: occurrence.id, vulnerability_id: vuln.id } }.to_json
  end

  let(:dependency_updates) do
    [
      { name: 'rack', previous_version: '2.0.9', new_version: '2.2.0' },
      { name: 'rake', previous_version: '12.3.2', new_version: '13.0.1' }
    ]
  end

  let(:failed_dependencies) { [] }

  let(:output_json) do
    {
      dependency_updates: dependency_updates,
      updated_files: [{ directory: '/', name: 'Gemfile.lock', content: "updated\n" }],
      failed_dependencies: failed_dependencies
    }.to_json
  end

  let(:merge_request) { execute.payload[:merge_request] }

  subject(:execute) do
    described_class.new(project: project, pipeline: pipeline, raw_remediations: raw_remediations).execute
  end

  before_all do
    create(:sbom_occurrences_vulnerability, occurrence: rack, vulnerability: rack_vulnerability)
    create(:sbom_occurrences_vulnerability, occurrence: rake, vulnerability: rake_vulnerability)
    create(:sbom_occurrences_vulnerability, occurrence: rack, vulnerability: second_rack_vulnerability)
  end

  before do
    allow(Gitlab::AppLogger).to receive(:warn)

    stub_licensed_features(dependency_scanning: true)
    stub_ee_application_setting(allow_top_level_group_owners_to_create_service_accounts: true)
    allow_next_instance_of(Namespaces::ServiceAccounts::ProjectCreateService) do |service|
      allow(service).to receive(:can_create_service_account?).and_return(true)
    end

    allow(pipeline).to receive(:find_job_with_archive_artifacts).with('workload').and_return(build)
    allow(Gitlab::Ci::ArtifactFileReader).to receive(:new)
      .with(build, max_archive_size: 5.megabytes)
      .and_return(instance_double(Gitlab::Ci::ArtifactFileReader, read: output_json))
    allow(build).to receive(:variables).and_return([
      instance_double(Gitlab::Ci::Variables::Collection::Item,
        key: 'DEPENDENCY_MANAGEMENT_SOURCE_REF', value: source_branch_name)
    ])
  end

  after do
    project.repository.delete_branch(source_branch_name) if project.repository.branch_exists?(source_branch_name)
  end

  it 'opens one merge request with one commit, titled for the lockfile', :aggregate_failures do
    expect(merge_request).to have_attributes(
      title: 'Security: Update dependencies in Gemfile.lock',
      source_branch: source_branch_name
    )
    expect(project.repository.commit(source_branch_name).parent_ids).to eq([pipeline.sha])
  end

  it 'links the vulnerabilities of every dependency it updated' do
    expect(merge_request.vulnerability_merge_request_links.map(&:vulnerability))
      .to match_array([rack_vulnerability, rake_vulnerability, second_rack_vulnerability])
  end

  it 'records one row per dependency, at the version the updater proposed' do
    expect(DependencyManagement::Remediation.where(merge_request: merge_request)
      .pluck(:package_name, :current_version, :target_version))
      .to contain_exactly(%w[rack 2.0.9 2.2.0], %w[rake 12.3.2 13.0.1])
  end

  it 'lists each package once in the tracking table, with all of its vulnerabilities', :aggregate_failures do
    rack_row = merge_request.description.lines.find { |line| line.start_with?('| `rack` |') }

    expect(rack_row).to include('| `2.0.9` | `2.2.0` | minor |', 'Updated')
    expect(rack_row.scan('/security/vulnerabilities/').size).to eq(2)
    expect(merge_request.description).to include('| `rake` | `12.3.2` | `13.0.1` | major |')
  end

  it 'titles the commit for the lockfile' do
    execute

    expect(project.repository.commit(source_branch_name).title).to eq('Security: Update dependencies in Gemfile.lock')
  end

  it 'names every vulnerability in the commit message' do
    execute
    message = project.repository.commit(source_branch_name).message

    expect(message).to include("- #{rack_vulnerability.title} (high)", "- #{rake_vulnerability.title} (medium)",
      "- #{second_rack_vulnerability.title} (low)")
  end

  it 'tracks the merge request with the purl type of the lockfile' do
    expect { execute }
      .to trigger_internal_events('create_dependency_management_auto_remediation_mr')
      .with(project: project, additional_properties: { purl_type: 'gem', merge_request_id: kind_of(Integer) })
  end

  context 'when the same pipeline finishes twice' do
    def run
      described_class.new(project: project, pipeline: pipeline, raw_remediations: raw_remediations).execute
    end

    it 'keeps one merge request, one commit on the pipeline SHA, and the same links and rows', :aggregate_failures do
      first = run.payload[:merge_request]
      rows = DependencyManagement::Remediation.where(merge_request: first).pluck(:package_name, :target_version)

      expect(run).to be_success
      expect(project.merge_requests.where(source_branch: source_branch_name)).to contain_exactly(first)
      expect(project.repository.commit(source_branch_name).parent_ids).to eq([pipeline.sha])
      expect(first.reload.vulnerability_merge_request_links.count).to eq(3)
      expect(DependencyManagement::Remediation.where(merge_request: first).pluck(:package_name, :target_version))
        .to match_array(rows)
    end
  end

  context 'when a refresh runs on a merge request that already has links' do
    let_it_be(:hand_linked_vulnerability) { create(:vulnerability, :with_finding, project: project) }

    let(:pairs) { [[rack, rack_vulnerability], [rake, rake_vulnerability]] }
    let(:rake_failure) do
      { name: 'rake', directory: '/', stage: 'update_check', reason: 'Dependabot::PrivateSourceTimedOut: x' }
    end

    def run_batch(pairs, updates, failures: [])
      output = { dependency_updates: updates, failed_dependencies: failures,
                 updated_files: [{ directory: '/', name: 'Gemfile.lock', content: "#{updates.size}\n" }] }.to_json
      allow(Gitlab::Ci::ArtifactFileReader).to receive(:new)
        .with(build, max_archive_size: 5.megabytes)
        .and_return(instance_double(Gitlab::Ci::ArtifactFileReader, read: output))
      raw = pairs.map { |occurrence, vuln| { occurrence_id: occurrence.id, vulnerability_id: vuln.id } }.to_json

      described_class.new(project: project, pipeline: pipeline, raw_remediations: raw).execute.payload[:merge_request]
    end

    it 'tracks a failed cleanup and still updates the merge request', :aggregate_failures do
      merge_request = run_batch([[rack, rack_vulnerability], [rake, rake_vulnerability]], dependency_updates)
      allow(Vulnerabilities::MergeRequestLink).to receive(:id_in).and_raise(ActiveRecord::StatementInvalid)
      allow(DependencyManagement::Remediation).to receive(:detach_from_merge_request)
        .and_raise(ActiveRecord::StatementInvalid)
      allow(Gitlab::ErrorTracking).to receive(:track_exception)

      expect(run_batch([[rack, rack_vulnerability]], dependency_updates.first(1))).to eq(merge_request)
      expect(Gitlab::ErrorTracking).to have_received(:track_exception)
        .with(an_instance_of(ActiveRecord::StatementInvalid), anything).twice
    end

    it 'still reindexes the other unlinked vulnerabilities when one reindex fails', :aggregate_failures do
      merge_request = run_batch([[rack, rack_vulnerability], [rack, second_rack_vulnerability],
        [rake, rake_vulnerability]], dependency_updates)
      dropped = [rack_vulnerability, second_rack_vulnerability]
      failed = []
      allow(Vulnerabilities::Reads::UpsertService).to receive(:new)
        .and_wrap_original do |original, vuln, *args, **kwargs|
          if dropped.include?(vuln) && failed.empty?
            failed << vuln
            raise ActiveRecord::StatementInvalid
          end

          original.call(vuln, *args, **kwargs)
        end
      allow(Gitlab::ErrorTracking).to receive(:track_exception)

      run_batch([[rake, rake_vulnerability]], dependency_updates.last(1))

      expect(Vulnerabilities::Reads::UpsertService).to have_received(:new).with(dropped.excluding(failed).first,
        { has_merge_request: false }, anything)
      expect(Gitlab::ErrorTracking).to have_received(:track_exception)
        .with(an_instance_of(ActiveRecord::StatementInvalid), anything).once
      expect(merge_request.reload.vulnerability_merge_request_links.map(&:vulnerability))
        .to contain_exactly(rake_vulnerability)
    end

    it 'keeps the link when a new vulnerability replaces it for a dependency the batch still bumps' do
      merge_request = run_batch([[rack, rack_vulnerability]], dependency_updates.first(1))

      newer_rack = dependency_updates.first(1).map { |update| update.merge(new_version: '2.2.1') }
      run_batch([[rack, second_rack_vulnerability]], newer_rack)

      expect(merge_request.reload.vulnerability_merge_request_links.map(&:vulnerability))
        .to contain_exactly(rack_vulnerability, second_rack_vulnerability)
    end

    it 'removes its link and detaches its row, and keeps a link a person added', :aggregate_failures do
      merge_request = run_batch([[rack, rack_vulnerability], [rake, rake_vulnerability]], dependency_updates)
      create(:vulnerabilities_merge_request_link,
        vulnerability: hand_linked_vulnerability, merge_request: merge_request)

      allow(Vulnerabilities::Reads::UpsertService).to receive(:new).and_call_original

      run_batch([[rack, rack_vulnerability]], dependency_updates.first(1))

      expect(Vulnerabilities::Reads::UpsertService).to have_received(:new)
        .with(rake_vulnerability, { has_merge_request: false },
          projects: project, findings: [rake_vulnerability.finding])
      expect(merge_request.reload.vulnerability_merge_request_links.map(&:vulnerability))
        .to contain_exactly(rack_vulnerability, hand_linked_vulnerability)
      expect(DependencyManagement::Remediation.where(project: project).pluck(:package_name, :merge_request_id))
        .to contain_exactly(['rack', merge_request.id], ['rake', nil])
    end

    it 'keeps has_merge_request for a dropped vulnerability another merge request still links' do
      run_batch([[rack, rack_vulnerability], [rake, rake_vulnerability]], dependency_updates)
      create(:vulnerabilities_merge_request_link, vulnerability: rake_vulnerability,
        merge_request: create(:merge_request, source_project: project, source_branch: 'fix-rake'))
      allow(Vulnerabilities::Reads::UpsertService).to receive(:new).and_call_original

      run_batch([[rack, rack_vulnerability]], dependency_updates.first(1))

      expect(Vulnerabilities::Reads::UpsertService).to have_received(:new)
        .with(rake_vulnerability, { has_merge_request: true },
          projects: project, findings: [rake_vulnerability.finding])
    end

    context 'when a refresh no longer updates a dependency' do
      using RSpec::Parameterized::TableSyntax

      where(:output_shape, :failures) do
        'lists it as failed'        | lazy { [rake_failure] }
        'names it in neither array' | []
      end

      with_them do
        it 'drops its own link and detaches its row', :aggregate_failures do
          merge_request = run_batch(pairs, dependency_updates)
          allow(Vulnerabilities::Reads::UpsertService).to receive(:new).and_call_original

          run_batch(pairs, dependency_updates.first(1), failures: failures)

          expect(merge_request.reload.vulnerability_merge_request_links.map(&:vulnerability))
            .to contain_exactly(rack_vulnerability)
          expect(Vulnerabilities::Reads::UpsertService).to have_received(:new).with(rake_vulnerability,
            { has_merge_request: false }, projects: project, findings: [rake_vulnerability.finding])
          expect(DependencyManagement::Remediation.where(project: project).pluck(:package_name, :merge_request_id))
            .to contain_exactly(['rack', merge_request.id], ['rake', nil])
        end
      end
    end

    it 'keeps a link whose vulnerability also sits on a dependency the batch updated' do
      create(:sbom_occurrences_vulnerability, occurrence: rake, vulnerability: second_rack_vulnerability)
      shared_pairs = [[rack, rack_vulnerability], [rake, second_rack_vulnerability]]
      merge_request = run_batch(shared_pairs, dependency_updates)

      run_batch(shared_pairs, dependency_updates.first(1), failures: [rake_failure])

      expect(merge_request.reload.vulnerability_merge_request_links.map(&:vulnerability))
        .to contain_exactly(rack_vulnerability, second_rack_vulnerability)
    end

    it 'keeps a link another source made for a dependency the batch did not update' do
      merge_request = run_batch(pairs, dependency_updates)
      Vulnerabilities::MergeRequestLink.find_by!(vulnerability: rake_vulnerability, merge_request: merge_request)
        .update!(source: :ai_workflow)

      run_batch(pairs, dependency_updates.first(1), failures: [rake_failure])

      expect(merge_request.reload.vulnerability_merge_request_links.map(&:vulnerability))
        .to contain_exactly(rack_vulnerability, rake_vulnerability)
    end

    it 'removes an auto-remediation link for a dependency the batch did not update, without a new commit',
      :aggregate_failures do
      merge_request = run_batch(pairs, dependency_updates.first(1), failures: [rake_failure])
      create(:vulnerabilities_merge_request_link, vulnerability: rake_vulnerability, merge_request: merge_request,
        source: :auto_remediation)
      merge_request.ensure_merge_request_diff
      merge_request.update_column(:merge_status, 'unchecked')
      head = project.repository.commit(source_branch_name).id

      travel_to(1.minute.from_now) { run_batch(pairs, dependency_updates.first(1), failures: [rake_failure]) }

      expect(project.repository.commit(source_branch_name).id).to eq(head)
      expect(merge_request.reload.vulnerability_merge_request_links.map(&:vulnerability))
        .to contain_exactly(rack_vulnerability)
    end

    it 'drops the link of a dependency a maintainer has since closed at that version' do
      merge_request = run_batch(pairs, dependency_updates)
      DependencyManagement::Remediation.find_by!(project: project, package_name: 'rake', current_version: '12.3.2')
        .update!(state: :dismissed, target_version: '13.0.1', dismissed_at: Time.utc(2026, 11, 2),
          merge_request: create(:merge_request, :closed, source_project: project, source_branch: 'old'))

      run_batch(pairs, dependency_updates)

      expect(merge_request.reload.vulnerability_merge_request_links.map(&:vulnerability))
        .to contain_exactly(rack_vulnerability)
    end
  end

  context 'when the lockfile holds two versions of one package' do
    let_it_be(:old_rack_vulnerability) { create(:vulnerability, :with_finding, project: project, severity: :high) }
    let_it_be(:old_rack) do
      create(:sbom_occurrence, project: project, component: rack.component, package_manager: 'bundler',
        input_file_path: 'Gemfile.lock', component_version: create(:sbom_component_version, component: rack.component,
          version: '1.6.0'))
    end

    let(:raw_remediations) do
      [[rack, rack_vulnerability], [old_rack, old_rack_vulnerability]]
        .map { |occurrence, vuln| { occurrence_id: occurrence.id, vulnerability_id: vuln.id } }.to_json
    end

    let(:dependency_updates) { [{ name: 'rack', previous_version: '2.0.9', new_version: '2.2.0' }] }

    before_all do
      create(:sbom_occurrences_vulnerability, occurrence: old_rack, vulnerability: old_rack_vulnerability)
    end

    it 'gives the new version only to the version the updater moved from', :aggregate_failures do
      rows = merge_request.description.lines.select { |line| line.start_with?('| `rack` |') }

      expect(rows).to contain_exactly(a_string_including('| `2.0.9` | `2.2.0` |', 'Updated'),
        a_string_including('| `1.6.0` | - |', 'Not updated'))
      expect(DependencyManagement::Remediation.where(merge_request: merge_request)
        .pluck(:current_version, :target_version)).to contain_exactly(%w[2.0.9 2.2.0])
    end
  end

  context 'when the output names a dependency in neither array' do
    let(:dependency_updates) { [{ name: 'rack', previous_version: '2.0.9', new_version: '2.2.0' }] }

    it 'links only the vulnerabilities of the dependency it updated', :aggregate_failures do
      allow(Vulnerabilities::Reads::UpsertService).to receive(:new).and_call_original

      expect(merge_request.vulnerability_merge_request_links.map(&:vulnerability))
        .to contain_exactly(rack_vulnerability, second_rack_vulnerability)
      expect(Vulnerabilities::Reads::UpsertService).not_to have_received(:new).with(rake_vulnerability, any_args)
    end
  end

  context 'when the output names none of the batch' do
    let(:dependency_updates) { [{ name: 'thor', previous_version: '1.0.0', new_version: '1.2.0' }] }

    it 'opens the merge request with no links', :aggregate_failures do
      expect(merge_request.vulnerability_merge_request_links).to be_empty
      expect(merge_request.description).to include('Not updated')
    end
  end

  context 'when the updater failed one dependency' do
    let(:failed_dependencies) do
      [{ name: 'rake', directory: '/', stage: 'update_check', reason: 'Dependabot::PrivateSourceTimedOut: registry' }]
    end

    let(:dependency_updates) { [{ name: 'rack', previous_version: '2.0.9', new_version: '2.2.0' }] }

    it 'shows the failure in plain language and records no row for it', :aggregate_failures do
      expect(merge_request.description).to include('Failed: A private package registry did not respond in time.')
      expect(DependencyManagement::Remediation.where(merge_request: merge_request).pluck(:package_name))
        .to eq(['rack'])
    end

    it 'links and names in the commit message only the vulnerabilities of the dependency it updated',
      :aggregate_failures do
      expect(merge_request.vulnerability_merge_request_links.map(&:vulnerability))
        .to contain_exactly(rack_vulnerability, second_rack_vulnerability)
      expect(project.repository.commit(source_branch_name).message).not_to include(rake_vulnerability.title)
    end

    context 'when the updater also lists it as updated' do
      let(:dependency_updates) do
        [
          { name: 'rack', previous_version: '2.0.9', new_version: '2.2.0' },
          { name: 'rake', previous_version: '12.3.2', new_version: '13.0.1' }
        ]
      end

      it 'treats it as failed', :aggregate_failures do
        expect(merge_request.description).not_to include('`13.0.1`')
        expect(DependencyManagement::Remediation.where(merge_request: merge_request).pluck(:package_name))
          .to eq(['rack'])
      end
    end

    context 'when the retry dropped it in favour of another dependency' do
      let(:failed_dependencies) do
        [{ name: 'rake', directory: '/', stage: 'file_update', conflicts_with: 'rack',
           reason: 'Dependabot::DependencyFileNotResolvable: rake is incompatible with rack' }]
      end

      it 'names the dependency the updater kept' do
        expect(merge_request.description).to include('Failed: Could not be updated together with `rack`.')
      end
    end
  end

  it 'releases the workload claim for its branch' do
    expect(DependencyManagement::SecurityUpdate::WorkloadInFlight)
      .to receive(:release).with(project, source_branch_name)

    execute
  end

  context 'when the pipeline has no workload job' do
    before do
      allow(pipeline).to receive(:find_job_with_archive_artifacts).with('workload').and_return(nil)
    end

    it 'refuses the batch and releases no claim, as it cannot tell the branch', :aggregate_failures do
      expect(DependencyManagement::SecurityUpdate::WorkloadInFlight).not_to receive(:release)

      expect(execute).to be_error
    end
  end

  context 'when recording a row raises' do
    before do
      allow(DependencyManagement::Remediation).to receive(:record_proposal).and_raise(ActiveRecord::StatementInvalid)
      allow(Gitlab::ErrorTracking).to receive(:track_exception)
    end

    it 'tracks the error and still opens the merge request', :aggregate_failures do
      expect(execute).to be_success
      expect(Gitlab::ErrorTracking).to have_received(:track_exception)
        .with(an_instance_of(ActiveRecord::StatementInvalid), hash_including(project_id: project.id)).twice
    end
  end

  context 'when an occurrence has no purl type' do
    before do
      Sbom::Component.id_in(rake.component_id).update_all(purl_type: nil)
    end

    it 'records no row for it' do
      expect(DependencyManagement::Remediation.where(merge_request: merge_request).pluck(:package_name))
        .to contain_exactly('rack')
    end
  end

  context 'when the workload names pairs that do not resolve' do
    let_it_be(:other_project_vulnerability) { create(:vulnerability, :with_finding) }
    let_it_be(:unsupported_occurrence) do
      occurrence = create(:sbom_occurrence, project: project, package_manager: 'conan', input_file_path: 'conan.lock')
      create(:sbom_occurrences_vulnerability, occurrence: occurrence, vulnerability: rake_vulnerability)
      occurrence
    end

    let(:raw_remediations) do
      [
        { occurrence_id: rack.id, vulnerability_id: rack_vulnerability.id },
        { occurrence_id: non_existing_record_id, vulnerability_id: rake_vulnerability.id },
        { occurrence_id: rake.id, vulnerability_id: rack_vulnerability.id },
        { occurrence_id: rack.id, vulnerability_id: other_project_vulnerability.id },
        { occurrence_id: unsupported_occurrence.id, vulnerability_id: rake_vulnerability.id },
        'not a pair'
      ].to_json
    end

    it 'opens the merge request with the pairs that resolve' do
      expect(merge_request.vulnerability_merge_request_links.map(&:vulnerability)).to eq([rack_vulnerability])
    end

    it 'logs the ids of each pair it skips', :aggregate_failures do
      execute

      expect(Gitlab::AppLogger).to have_received(:warn).with(hash_including(
        'message' => 'DependencyManagement: skipping a remediation pair the workload named',
        'occurrence_id' => rake.id,
        'vulnerability_id' => rack_vulnerability.id
      ))
      expect(Gitlab::AppLogger).to have_received(:warn).with(hash_including(
        'message' => 'DependencyManagement: skipping a remediation pair the workload named'
      )).exactly(5).times
    end
  end

  context 'when the pairs are not JSON' do
    let(:raw_remediations) { '{' }

    it 'logs the parse error and refuses the batch', :aggregate_failures do
      allow(Gitlab::AppLogger).to receive(:error)

      expect(execute.message).to eq('No remediations for the batch')
      expect(Gitlab::AppLogger).to have_received(:error).with(hash_including(
        'message' => 'DependencyManagement: cannot parse the remediation pairs the workload carries'
      ))
    end
  end

  context 'when a maintainer closed a proposal for one dependency' do
    let_it_be(:closed_merge_request) { create(:merge_request, :closed, source_project: project, source_branch: 'old') }

    let(:closed_target) { '13.0.1' }

    before do
      create(:dependency_management_remediation, :dismissed, project: project, purl_type: :gem, package_name: 'rake',
        input_file_path: 'Gemfile.lock', current_version: '12.3.2', target_version: closed_target,
        merge_request: closed_merge_request, dismissed_at: Time.utc(2026, 11, 2))
    end

    it 'opens the batch, but neither links nor records the dependency proposed at that version again',
      :aggregate_failures do
      expect(merge_request.vulnerability_merge_request_links.map(&:vulnerability))
        .to match_array([rack_vulnerability, second_rack_vulnerability])
      expect(DependencyManagement::Remediation.where(merge_request: merge_request).pluck(:package_name))
        .to eq(['rack'])
      expect(project.repository.commit(source_branch_name).message).not_to include(rake_vulnerability.title)
    end

    it 'marks it in the table with the merge request that closed it', :aggregate_failures do
      expect(merge_request.description).to include('| `rake` | `12.3.2` | `13.0.1` | major |  | ' \
        'Updated to a version closed earlier |')
      expect(merge_request.description).to include("A maintainer closed a proposal at `13.0.1` on 2026-11-02 in " \
        "#{closed_merge_request.to_reference(project)}.")
    end

    context 'when the merge request that closed it is gone' do
      before do
        DependencyManagement::Remediation.where(project: project, package_name: 'rake')
          .update_all(merge_request_id: nil)
      end

      it 'still marks it in the table, but names no merge request', :aggregate_failures do
        expect(merge_request.description).to include('Updated to a version closed earlier')
        expect(merge_request.description).not_to include('A maintainer closed a proposal')
      end
    end

    context 'when the updater proposes another version' do
      let(:closed_target) { '13.0.0' }

      it 'treats the dependency as any other', :aggregate_failures do
        expect(merge_request.vulnerability_merge_request_links.map(&:vulnerability)).to include(rake_vulnerability)
        expect(merge_request.description).not_to include('closed earlier')
      end
    end

    context 'when every proposed dependency is at a version a maintainer closed' do
      before do
        create(:dependency_management_remediation, :dismissed, project: project, purl_type: :gem,
          package_name: 'rack', input_file_path: 'Gemfile.lock', current_version: '2.0.9', target_version: '2.2.0')
      end

      it 'opens nothing and logs the skip for the batch branch', :aggregate_failures do
        allow(Gitlab::AppLogger).to receive(:info)

        expect { execute }.not_to change { MergeRequest.count }
        expect(execute.payload).to include(skipped: true)
        expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
          'message' => 'DependencyManagement: skipping a batch whose every proposed version was closed',
          'source_branch' => source_branch_name
        )).at_least(:once)
      end

      it 'does not reschedule, since a reschedule run would admit the same lockfile' do
        expect(DependencyManagement::SecurityUpdate::RescheduleWorker).not_to receive(:perform_async)

        execute
      end

      context 'when a person closed the batch merge request' do
        before do
          allow_next_instance_of(DependencyManagement::SecurityUpdate::UserClosedRemediationsFinder) do |finder|
            allow(finder).to receive(:dismissed_branch?).with(source_branch_name).and_return(true)
          end
        end

        it 'reschedules, since a reschedule run gives the slot to another lockfile' do
          expect(DependencyManagement::SecurityUpdate::RescheduleWorker).to receive(:perform_async).with(project.id)

          execute
        end
      end

      context 'when the batch already has an open merge request' do
        let!(:open_merge_request) do
          create(:merge_request, source_project: project, source_branch: source_branch_name,
            target_branch: project.default_branch)
        end

        it 'leaves it as it is and starts the cooldown, so the next run does not refresh it again',
          :aggregate_failures do
          expect(DependencyManagement::SecurityUpdate::RefreshCooldown).to receive(:start).with(open_merge_request)

          expect(execute.payload).to include(skipped: true, merge_request: open_merge_request)
        end
      end
    end
  end

  it 'does not run the single-dependency dismissal check, which reads one vulnerability' do
    expect(DependencyManagement::SecurityUpdate::RemediationDismissalChecker).not_to receive(:new)

    expect(merge_request).to be_persisted
  end

  context 'when the occurrences name no lockfile' do
    let_it_be(:pathless) do
      component = create(:sbom_component, :bundler, name: 'json')

      create(:sbom_occurrence, project: project, component: component, package_manager: 'bundler',
        component_version: create(:sbom_component_version, component: component, version: '2.3.0'))
    end

    let(:raw_remediations) { [{ occurrence_id: pathless.id, vulnerability_id: rack_vulnerability.id }].to_json }

    before_all do
      # The factory fills the path in from the source, so it is cleared afterwards.
      Sbom::Occurrence.id_in(pathless.id).update_all(input_file_path: nil)
      create(:sbom_occurrences_vulnerability, occurrence: pathless, vulnerability: rack_vulnerability)
    end

    it 'refuses the batch before it commits anything', :aggregate_failures do
      expect(execute.message).to eq('The batch names no lockfile')
      expect(project.repository.branch_exists?(source_branch_name)).to be(false)
    end
  end

  context 'with no remediations' do
    let(:raw_remediations) { '[]' }

    it 'refuses the batch and still releases the claim', :aggregate_failures do
      expect(DependencyManagement::SecurityUpdate::WorkloadInFlight)
        .to receive(:release).with(project, source_branch_name)

      expect(execute).to be_error
      expect(execute.message).to eq('No remediations for the batch')
    end
  end

  describe '.release_claim', :clean_gitlab_redis_shared_state do
    let(:job_variables) do
      [
        { key: 'DEPENDENCY_MANAGEMENT_REMEDIATIONS', value: raw_remediations },
        { key: 'DEPENDENCY_MANAGEMENT_SOURCE_REF', value: source_branch_name }
      ]
    end

    let(:claimed_refs) { DependencyManagement::SecurityUpdate::WorkloadInFlight.source_refs(project) }

    subject(:release_claim) { described_class.release_claim(pipeline, reason: :artifact_missing) }

    before do
      DependencyManagement::SecurityUpdate::WorkloadInFlight.claim(project, source_branch_name)
    end

    context 'with the workload job of a batch' do
      before do
        create(:ci_build, :failed, name: 'workload', pipeline: pipeline, yaml_variables: job_variables)
        allow(Gitlab::AppLogger).to receive(:info)
      end

      it 'releases the claim and logs why', :aggregate_failures do
        release_claim

        expect(claimed_refs).to be_empty
        expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
          message: 'DependencyManagement: released the claim of a batch workload the service did not process',
          claim_release_reason: :artifact_missing
        ))
      end

      it 'does not back off the batch of a pipeline that succeeded' do
        release_claim

        expect(DependencyManagement::SecurityUpdate::WorkloadInFlight.backed_off?(project, source_branch_name))
          .to be(false)
      end

      context 'when the pipeline failed' do
        let(:pipeline) { create(:ci_pipeline, :failed, project: project, sha: project.repository.commit.sha) }

        subject(:release_claim) { described_class.release_claim(pipeline, reason: :pipeline_unsuccessful) }

        it 'backs off the batch' do
          release_claim

          expect(DependencyManagement::SecurityUpdate::WorkloadInFlight.backed_off?(project, source_branch_name))
            .to be(true)
        end

        it 'backs off the batch before it releases the claim' do
          expect(DependencyManagement::SecurityUpdate::WorkloadInFlight)
            .to receive(:back_off).with(project, source_branch_name).ordered.and_call_original
          expect(DependencyManagement::SecurityUpdate::WorkloadInFlight)
            .to receive(:release).with(project, source_branch_name).ordered.and_call_original

          release_claim
        end
      end
    end

    context 'without a workload job' do
      it 'keeps the claim' do
        release_claim

        expect(claimed_refs).to contain_exactly(source_branch_name)
      end
    end

    context 'when the workload job is not a batch' do
      using RSpec::Parameterized::TableSyntax

      where(:remediations, :source_ref) do
        nil                    | ref(:source_branch_name)
        ref(:raw_remediations) | nil
        ref(:raw_remediations) | 'dependency-management/bundler/rack-2.0.9'
      end

      with_them do
        before do
          variables = { 'DEPENDENCY_MANAGEMENT_REMEDIATIONS' => remediations,
                        'DEPENDENCY_MANAGEMENT_SOURCE_REF' => source_ref }.compact.map { |key, value| { key:, value: } }
          create(:ci_build, :failed, name: 'workload', pipeline: pipeline, yaml_variables: variables)
        end

        it 'keeps the claim' do
          release_claim

          expect(claimed_refs).to contain_exactly(source_branch_name)
        end
      end
    end
  end
end
