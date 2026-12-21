# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DependencyManagement::Remediation, feature_category: :dependency_management do
  let_it_be(:project) { create(:project) }

  subject(:remediation) { build(:dependency_management_remediation, project: project) }

  it { is_expected.to be_valid }

  describe 'associations' do
    it { is_expected.to belong_to(:project).required }
    it { is_expected.to belong_to(:merge_request).optional }
    it { is_expected.to have_many(:dismissals).class_name('DependencyManagement::RemediationDismissal') }
  end

  describe 'enums' do
    it { is_expected.to define_enum_for(:purl_type).with_values(::Enums::Sbom.purl_types) }
    it { is_expected.to define_enum_for(:state).with_values(described_class::STATES) }
  end

  describe 'validations' do
    it { is_expected.to validate_presence_of(:purl_type) }
    it { is_expected.to validate_presence_of(:state) }
    it { is_expected.to validate_presence_of(:package_name) }
    it { is_expected.to validate_length_of(:package_name).is_at_most(255) }
    it { is_expected.to validate_presence_of(:current_version) }
    it { is_expected.to validate_length_of(:current_version).is_at_most(255) }
    it { is_expected.to validate_presence_of(:target_version) }
    it { is_expected.to validate_length_of(:target_version).is_at_most(255) }
    it { is_expected.to validate_length_of(:input_file_path).is_at_most(1024) }

    it 'accepts a blank input_file_path for a root manifest' do
      remediation.input_file_path = ''

      expect(remediation).to be_valid
    end

    it 'rejects a nil input_file_path' do
      remediation.input_file_path = nil

      expect(remediation).not_to be_valid
    end
  end

  describe 'uniqueness of the dependency location' do
    let(:attributes) do
      { project: project, purl_type: :npm, package_name: 'lodash', input_file_path: 'package.json' }
    end

    before do
      create(:dependency_management_remediation, **attributes)
    end

    it 'rejects a second row for the same location' do
      expect { create(:dependency_management_remediation, **attributes) }
        .to raise_error(ActiveRecord::RecordInvalid)
    end

    # The validation races, so the index is what actually enforces this.
    it 'rejects a second row even when validations are skipped' do
      duplicate = build(:dependency_management_remediation, **attributes)

      expect { duplicate.save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
    end

    it 'allows the same dependency in another manifest' do
      expect { create(:dependency_management_remediation, **attributes, input_file_path: 'ui/package.json') }
        .to change { described_class.count }.by(1)
    end

    it 'allows the same package name under another ecosystem' do
      expect { create(:dependency_management_remediation, **attributes, purl_type: :pypi) }
        .to change { described_class.count }.by(1)
    end

    # npm allows the same package installed at several versions in one
    # manifest, each remediated on its own.
    it 'allows the same dependency at another installed version' do
      expect { create(:dependency_management_remediation, **attributes, current_version: '1.2.0') }
        .to change { described_class.count }.by(1)
    end
  end

  describe '.record_proposal' do
    let_it_be(:merge_request) { create(:merge_request, source_project: project) }

    def record(target_version:, merge_request: nil, current_version: '4.17.11')
      described_class.record_proposal(
        project: project,
        merge_request: merge_request || self.merge_request,
        purl_type: 'npm',
        package_name: 'lodash',
        input_file_path: 'package.json',
        current_version: current_version,
        target_version: target_version
      )
    end

    it 'inserts a row in the open state' do
      expect { record(target_version: '4.17.21') }.to change { described_class.count }.by(1)

      expect(described_class.last).to have_attributes(
        project_id: project.id,
        merge_request_id: merge_request.id,
        purl_type: 'npm',
        package_name: 'lodash',
        input_file_path: 'package.json',
        current_version: '4.17.11',
        target_version: '4.17.21',
        state: 'open'
      )
    end

    it 'stores a nil input_file_path as an empty string' do
      described_class.record_proposal(
        project: project, merge_request: merge_request, purl_type: 'npm',
        package_name: 'lodash', input_file_path: nil, current_version: '4.17.11', target_version: '4.17.21'
      )

      expect(described_class.last.input_file_path).to eq('')
    end

    # A different installed version is a different remediation, not a resurface.
    it 'keeps rows for each installed version of the dependency' do
      record(target_version: '4.17.21')

      expect { record(target_version: '4.17.21', current_version: '1.2.0') }
        .to change { described_class.count }.by(1)
    end

    context 'when the location already has a row' do
      let_it_be(:newer_merge_request) do
        create(:merge_request, source_project: project, source_branch: 'dependency-management/lodash-5.x')
      end

      before do
        record(target_version: '4.17.21')
        described_class.last.update!(state: :dismissed)
      end

      # Safe because we only propose again above what was dismissed.
      it 'overwrites it rather than adding a second row' do
        expect { record(target_version: '4.17.22', merge_request: newer_merge_request) }
          .not_to change { described_class.count }

        expect(described_class.last).to have_attributes(
          target_version: '4.17.22',
          state: 'open',
          merge_request_id: newer_merge_request.id
        )
      end

      # The row is open again, so a leftover date would read as a live dismissal.
      it 'clears the dismissal date when it resurfaces' do
        described_class.last.update!(dismissed_at: 1.day.ago)

        record(target_version: '4.17.22', merge_request: newer_merge_request)

        expect(described_class.last.dismissed_at).to be_nil
      end

      it 'keeps the original created_at' do
        original = described_class.last.created_at

        travel_to(1.hour.from_now) do
          record(target_version: '4.17.22')
        end

        expect(described_class.last.created_at).to be_within(1.second).of(original)
        expect(described_class.last.updated_at).to be > original
      end

      # The title-based check misses unparseable titles, so without this the row
      # loses both the decision and the merge request that carried it.
      it 'keeps the dismissal when the target has not moved' do
        record(target_version: '4.17.21', merge_request: newer_merge_request)

        expect(described_class.last).to have_attributes(
          target_version: '4.17.21',
          state: 'dismissed',
          merge_request_id: merge_request.id
        )
      end

      # updated_at moves with every attempt, which is why the date has a column.
      it 'holds the dismissal date still across re-proposals' do
        dismissed_at = 1.day.ago
        described_class.last.update!(dismissed_at: dismissed_at)

        record(target_version: '4.17.21', merge_request: newer_merge_request)

        expect(described_class.last.dismissed_at).to be_within(1.second).of(dismissed_at)
      end

      # The lowest fix is often below the closed version, and nobody has seen it yet.
      it 'resurfaces for a lower target' do
        described_class.last.update!(dismissed_at: 1.day.ago)

        record(target_version: '4.17.15', merge_request: newer_merge_request)

        expect(described_class.last).to have_attributes(
          target_version: '4.17.15',
          state: 'open',
          dismissed_at: nil,
          merge_request_id: newer_merge_request.id
        )
      end

      it 'stores the close before a lower target resets the row', :aggregate_failures do
        dismissed_at = 1.day.ago
        row = described_class.last
        row.update!(dismissed_at: dismissed_at)

        expect { record(target_version: '4.17.15', merge_request: newer_merge_request) }
          .to change { DependencyManagement::RemediationDismissal.count }.by(1)

        expect(DependencyManagement::RemediationDismissal.last).to have_attributes(
          remediation_id: row.id,
          merge_request_id: merge_request.id,
          version: '4.17.21'
        )
        expect(DependencyManagement::RemediationDismissal.last.dismissed_at).to be_within(1.second).of(dismissed_at)
      end

      context 'when the row was dismissed before dismissed_at existed' do
        it 'dates the close from its merge request' do
          closed_at = 3.days.ago
          merge_request.metrics.update!(latest_closed_at: closed_at)

          record(target_version: '4.17.15', merge_request: newer_merge_request)

          expect(DependencyManagement::RemediationDismissal.last.dismissed_at).to be_within(1.second).of(closed_at)
        end

        it 'dates the close to now when its merge request has no close time', :freeze_time do
          merge_request.metrics.update!(latest_closed_at: nil)

          record(target_version: '4.17.15', merge_request: newer_merge_request)

          expect(DependencyManagement::RemediationDismissal.last.dismissed_at).to eq(Time.current)
        end

        it 'dates the close to now when its merge request has no metrics', :freeze_time do
          MergeRequest::Metrics.where(merge_request_id: merge_request.id).delete_all

          record(target_version: '4.17.15', merge_request: newer_merge_request)

          expect(DependencyManagement::RemediationDismissal.last.dismissed_at).to eq(Time.current)
        end

        it 'dates the close to now when its merge request is gone', :freeze_time do
          described_class.last.update!(merge_request_id: nil)

          record(target_version: '4.17.15', merge_request: newer_merge_request)

          expect(DependencyManagement::RemediationDismissal.last).to have_attributes(
            merge_request_id: nil, dismissed_at: Time.current)
        end
      end

      it 'stores no close when the row keeps its dismissal' do
        expect { record(target_version: '4.17.21', merge_request: newer_merge_request) }
          .not_to change { DependencyManagement::RemediationDismissal.count }
      end

      it 'keeps the dismissal for the same version written differently' do
        record(target_version: 'v4.17.21', merge_request: newer_merge_request)

        expect(described_class.last).to have_attributes(target_version: '4.17.21', state: 'dismissed')
      end

      context 'when dependency_management_exact_version_dismissals is disabled' do
        before do
          stub_feature_flags(dependency_management_exact_version_dismissals: false)
        end

        it 'keeps the dismissal and its ceiling for a lower target' do
          record(target_version: '4.17.15', merge_request: newer_merge_request)

          expect(described_class.last).to have_attributes(
            target_version: '4.17.21',
            state: 'dismissed',
            merge_request_id: merge_request.id
          )
        end

        it 'resurfaces for a higher target, storing the close first', :aggregate_failures do
          expect { record(target_version: '4.17.22', merge_request: newer_merge_request) }
            .to change { DependencyManagement::RemediationDismissal.where(version: '4.17.21').count }.by(1)

          expect(described_class.last.state).to eq('open')
        end
      end

      # Repointing would make reopening the merge request that was actually
      # closed a silent no-op, which is the recovery path for a close nobody meant.
      it 'leaves the dismissal answerable to the merge request that was closed' do
        record(target_version: '4.17.21', merge_request: newer_merge_request)

        expect { described_class.withdraw_dismissal_for_merge_request(newer_merge_request) }
          .not_to change { described_class.last.state }.from('dismissed')

        expect { described_class.withdraw_dismissal_for_merge_request(merge_request) }
          .to change { described_class.last.state }.from('dismissed').to('open')
      end

      # Going quiet is the worse failure, so an unparseable pair resurfaces.
      it 'resurfaces when the versions cannot be compared' do
        record(target_version: 'not-a-version', merge_request: newer_merge_request)

        expect(described_class.last).to have_attributes(
          target_version: 'not-a-version',
          state: 'open'
        )
      end

      # An ecosystem with no semver dialect cannot be compared, so it resurfaces
      # for the same reason an unparseable version does.
      it 'resurfaces when the ecosystem has no dialect' do
        expect(described_class.send(:higher_version?, '4.17.22', '4.17.21', nil)).to be(true)
      end

      it 'resurfaces when the version parser raises' do
        allow(SemverDialects).to receive(:parse_version).and_raise(SemverDialects::Error.new('boom'))

        record(target_version: '4.17.22', merge_request: newer_merge_request)

        expect(described_class.last.state).to eq('open')
      end
    end
  end

  describe '.same_version?' do
    using RSpec::Parameterized::TableSyntax

    where(:purl_type, :candidate, :other, :expected) do
      'npm'      | '1.0.0'         | '1.0.0'  | true
      'cargo'    | '1.6.1'         | '1.16.3' | false
      'cargo'    | '1.16.3'        | '1.6.1'  | false
      'pypi'     | '1.0'           | '1.0.0'  | true
      'pypi'     | '2.0.post1'     | '2.0'    | false
      'maven'    | '1.0-RC1'       | '1.0'    | false
      'golang'   | 'v1.2.3'        | '1.2.3'  | true
      'composer' | '1.0'           | '1.0.0'  | true
      'nuget'    | '1.0'           | '1.0.0'  | true
      'gem'      | '1.0'           | '1.0.0'  | true
      'npm'      | 'not-a-version' | '1.0.0'  | false
      nil        | '1.0.0'         | '1.0.1'  | false
      nil        | '1.0.0'         | '1.0.0'  | true
    end

    with_them do
      it { expect(described_class.same_version?(candidate, other, purl_type)).to be(expected) }
    end

    it 'counts versions as different when the parser raises' do
      allow(SemverDialects).to receive(:parse_version).and_raise(SemverDialects::Error.new('boom'))

      expect(described_class.same_version?('1.0', '1.0.0', 'npm')).to be(false)
    end

    it 'yields the reason only when the versions cannot be compared', :aggregate_failures do
      expect { |block| described_class.same_version?('not-a-version', '1.0.0', 'npm', &block) }
        .to yield_with_args(a_string_including('not-a-version'))
      expect { |block| described_class.same_version?('1.0.0', '1.0.1', nil, &block) }
        .to yield_with_args('missing package type')
      expect { |block| described_class.same_version?('1.0', '1.0.0', 'npm', &block) }.not_to yield_control
      expect { |block| described_class.same_version?('x', 'x', nil, &block) }.not_to yield_control
    end
  end

  describe '.higher_version?' do
    it 'yields only when the versions cannot be compared', :aggregate_failures do
      expect { |block| described_class.higher_version?('not-a-version', '1.0.0', 'npm', &block) }.to yield_control
      expect { |block| described_class.higher_version?('1.0.1', '1.0.0', 'npm', &block) }.not_to yield_control
    end

    it 'yields when the dialect cannot order the two, and counts the candidate as higher', :aggregate_failures do
      allow(SemverDialects).to receive(:parse_version).and_return(Class.new { def <=>(_other); end }.new)

      expect { |block| described_class.higher_version?('1.0.1', '1.0.0', 'npm', &block) }
        .to yield_with_args('versions not comparable')
      expect(described_class.higher_version?('1.0.1', '1.0.0', 'npm')).to be(true)
    end
  end

  describe '.for_occurrence' do
    let_it_be(:component) { create(:sbom_component, :bundler, name: 'rails') }
    let_it_be(:occurrence) do
      create(:sbom_occurrence, project: project, component: component).tap do |occurrence|
        occurrence.update_column(:input_file_path, nil)
      end
    end

    let_it_be(:remediation) do
      create(:dependency_management_remediation,
        project: project,
        purl_type: :gem,
        package_name: 'rails',
        input_file_path: '',
        current_version: occurrence.version)
    end

    it 'matches an occurrence without a path to the row stored with an empty one' do
      expect(described_class.for_occurrence(project, occurrence)).to eq(remediation)
    end

    it 'returns nil without an occurrence' do
      expect(described_class.for_occurrence(project, nil)).to be_nil
    end
  end

  describe '.dismissed_for_occurrences' do
    let_it_be(:component) { create(:sbom_component, :bundler, name: 'rack') }
    let_it_be(:occurrence) do
      create(:sbom_occurrence, project: project, component: component, input_file_path: 'Gemfile.lock')
    end

    let_it_be(:other_occurrence) do
      create(:sbom_occurrence, project: project, component: component, input_file_path: 'api/Gemfile.lock',
        component_version: occurrence.component_version)
    end

    let_it_be(:moved_occurrence) do
      create(:sbom_occurrence, project: project, component: component, input_file_path: 'Gemfile.lock')
    end

    let_it_be(:dismissed) do
      create(:dependency_management_remediation, :dismissed, project: project, purl_type: :gem, package_name: 'rack',
        input_file_path: 'Gemfile.lock', current_version: occurrence.version, target_version: '2.2.0')
    end

    before_all do
      create(:dependency_management_remediation, project: project, purl_type: :gem, package_name: 'rack',
        input_file_path: 'api/Gemfile.lock', current_version: other_occurrence.version, target_version: '2.2.0')
      create(:dependency_management_remediation, :dismissed, project: project, purl_type: :gem, package_name: 'rack',
        input_file_path: 'other/Gemfile.lock', current_version: occurrence.version, target_version: '2.2.0')
      create(:dependency_management_remediation, :dismissed, project: project, purl_type: :gem, package_name: 'rack',
        input_file_path: 'Gemfile.lock', current_version: '0.0.1', target_version: '2.2.0')
    end

    it 'finds the dismissed row for the installed version in the same lockfile only' do
      expect(described_class.dismissed_for_occurrences(project, [occurrence, other_occurrence, moved_occurrence]))
        .to eq(occurrence.id => dismissed)
    end

    it 'matches an occurrence without a path to the row stored with an empty one' do
      pathless = create(:sbom_occurrence, project: project, component: component).tap do |created|
        created.update_column(:input_file_path, nil)
      end
      row = create(:dependency_management_remediation, :dismissed, project: project, purl_type: :gem,
        package_name: 'rack', input_file_path: '', current_version: pathless.version, target_version: '2.2.0')

      expect(described_class.dismissed_for_occurrences(project, [pathless])).to eq(pathless.id => row)
    end

    it 'returns nothing without occurrences' do
      expect(described_class.dismissed_for_occurrences(project, [])).to eq({})
    end

    it 'returns nothing when no occurrence has a version, without querying' do
      versionless = build(:sbom_occurrence, project: project, component: component, component_version: nil)

      recorder = ActiveRecord::QueryRecorder.new do
        expect(described_class.dismissed_for_occurrences(project, [versionless])).to eq({})
      end

      expect(recorder.count).to eq(0)
    end

    context 'with a merge request on the dismissed row' do
      let_it_be(:merge_request) { create(:merge_request, source_project: project) }

      before_all do
        described_class.id_in(dismissed.id).update_all(merge_request_id: merge_request.id)
      end

      it 'leaves the merge request unloaded by default' do
        row = described_class.dismissed_for_occurrences(project, [occurrence])[occurrence.id]

        expect(row.association(:merge_request)).not_to be_loaded
      end

      it 'preloads the merge request and its target project when asked' do
        rows = described_class.dismissed_for_occurrences(project, [occurrence], preload_merge_request: true)
        row = rows[occurrence.id]

        recorder = ActiveRecord::QueryRecorder.new { row.merge_request.to_reference(project) }

        expect(recorder.count).to eq(0)
      end
    end
  end

  describe '.open_occurrence_ids_for_merge_requests' do
    let_it_be(:merge_request) { create(:merge_request, source_project: project) }
    let_it_be(:other_merge_request) { create(:merge_request, source_project: project, source_branch: 'other') }
    let_it_be(:component) { create(:sbom_component, :bundler, name: 'rack') }

    def occurrence_with_row(input_file_path, merge_request:, state: :open, row_path: input_file_path)
      create(:sbom_occurrence, project: project, component: component, input_file_path: input_file_path).tap do |o|
        create(:dependency_management_remediation, state, project: project, merge_request: merge_request,
          purl_type: :gem, package_name: 'rack', input_file_path: row_path, current_version: o.version)
      end
    end

    it 'finds the occurrences with an open row on the merge requests only' do
      proposed = occurrence_with_row('Gemfile.lock', merge_request: merge_request)
      occurrence_with_row('a/Gemfile.lock', merge_request: merge_request, state: :dismissed)
      occurrence_with_row('b/Gemfile.lock', merge_request: other_merge_request)
      occurrence_with_row('c/Gemfile.lock', merge_request: nil)
      occurrence_with_row('d/Gemfile.lock', merge_request: merge_request, row_path: 'e/Gemfile.lock')

      expect(described_class.open_occurrence_ids_for_merge_requests(project, [merge_request]))
        .to contain_exactly(proposed.id)
    end

    it 'needs the row to match the package, purl type and installed version' do
      occurrence = create(:sbom_occurrence, project: project, component: component, input_file_path: 'f/Gemfile.lock')
      [{ current_version: '0.0.0-other' }, { package_name: 'rake' }, { purl_type: :npm }].each do |difference|
        create(:dependency_management_remediation, :open, project: project, merge_request: merge_request,
          purl_type: :gem, package_name: 'rack', input_file_path: 'f/Gemfile.lock', current_version: occurrence.version,
          **difference)
      end

      expect(described_class.open_occurrence_ids_for_merge_requests(project, [merge_request])).to be_empty
    end

    it 'needs the row to belong to the occurrence project' do
      other_project = create(:project)
      occurrence = create(:sbom_occurrence, project: project, component: component, input_file_path: 'g/Gemfile.lock')
      create(:dependency_management_remediation, :open, project: other_project, merge_request: merge_request,
        purl_type: :gem, package_name: 'rack', input_file_path: 'g/Gemfile.lock', current_version: occurrence.version)

      expect(described_class.open_occurrence_ids_for_merge_requests(project, [merge_request])).to be_empty
    end

    it 'matches an occurrence without a path to the row stored with an empty one' do
      pathless = occurrence_with_row('', merge_request: merge_request).tap do |o|
        o.update_column(:input_file_path, nil)
      end

      expect(described_class.open_occurrence_ids_for_merge_requests(project, [merge_request]))
        .to contain_exactly(pathless.id)
    end

    it 'returns nothing without merge requests, without querying' do
      recorder = ActiveRecord::QueryRecorder.new do
        expect(described_class.open_occurrence_ids_for_merge_requests(project, [])).to eq([])
      end

      expect(recorder.count).to eq(0)
    end
  end

  describe '.transition_for_merge_request' do
    let_it_be(:merge_request) { create(:merge_request, source_project: project) }
    let_it_be_with_reload(:remediation) do
      create(:dependency_management_remediation, project: project, merge_request: merge_request)
    end

    # A second real merge request, so a scope widened to every non-null row
    # cannot stay green. The nil row keeps the loose foreign key arm pinned.
    let_it_be_with_reload(:unrelated) do
      create(:dependency_management_remediation,
        project: project,
        package_name: 'axios',
        merge_request: create(:merge_request, source_project: project, source_branch: 'other-branch'))
    end

    let_it_be_with_reload(:orphaned) do
      create(:dependency_management_remediation, project: project, package_name: 'faraday', merge_request: nil)
    end

    it 'moves every row for that merge request' do
      expect { described_class.transition_for_merge_request(merge_request, :dismissed) }
        .to change { remediation.reload.state }.from('open').to('dismissed')
    end

    it 'accepts a string state' do
      expect { described_class.transition_for_merge_request(merge_request, 'merged') }
        .to change { remediation.reload.state }.to('merged')
    end

    it 'dates the dismissal from the close rather than from this call' do
      closed_at = 2.hours.ago
      merge_request.metrics.update!(latest_closed_at: closed_at)

      described_class.transition_for_merge_request(merge_request, :dismissed)

      expect(remediation.reload.dismissed_at).to be_within(1.second).of(closed_at)
    end

    # A merge request closed before metrics existed has no close time to read.
    it 'falls back to now when the close was not recorded' do
      merge_request.metrics.update!(latest_closed_at: nil)

      freeze_time do
        described_class.transition_for_merge_request(merge_request, :dismissed)

        expect(remediation.reload.dismissed_at).to be_within(1.second).of(Time.current)
      end
    end

    it 'clears the dismissal date for any other state' do
      remediation.update!(state: :dismissed, dismissed_at: 1.day.ago)

      expect { described_class.transition_for_merge_request(merge_request, :merged) }
        .to change { remediation.reload.dismissed_at }.to(nil)
    end

    # A nil id would otherwise match every orphaned row, in every project.
    it 'touches nothing for a merge request without an id' do
      expect { described_class.transition_for_merge_request(MergeRequest.new, :dismissed) }
        .to not_change { remediation.reload.state }
        .and not_change { unrelated.reload.state }
        .and not_change { orphaned.reload.state }
    end

    it 'leaves rows for other merge requests alone' do
      expect { described_class.transition_for_merge_request(merge_request, :dismissed) }
        .not_to change { unrelated.reload.state }
    end

    it 'raises on an unknown state rather than writing a meaningless value' do
      expect { described_class.transition_for_merge_request(merge_request, :nonsense) }
        .to raise_error(KeyError)
    end

    describe 'recording each close' do
      it 'records the closed version with its merge request and date', :aggregate_failures do
        closed_at = 2.hours.ago
        merge_request.metrics.update!(latest_closed_at: closed_at)

        expect { described_class.transition_for_merge_request(merge_request, :dismissed) }
          .to change { remediation.dismissals.count }.from(0).to(1)
        expect(remediation.dismissals.first).to have_attributes(
          version: '4.17.21', merge_request_id: merge_request.id, project_id: project.id
        )
        expect(remediation.dismissals.first.dismissed_at).to be_within(1.second).of(closed_at)
      end

      it 'keeps the later close when one version is closed twice', :aggregate_failures do
        merge_request.metrics.update!(latest_closed_at: 2.days.ago)
        described_class.transition_for_merge_request(merge_request, :dismissed)
        later = create(:merge_request, source_project: project, source_branch: 'later')
        later_closed_at = 1.hour.ago
        later.ensure_metrics!
        later.metrics.update!(latest_closed_at: later_closed_at)
        remediation.update!(merge_request: later)

        described_class.transition_for_merge_request(later, :dismissed)

        expect(remediation.dismissals.sole.merge_request_id).to eq(later.id)
        expect(remediation.dismissals.sole.dismissed_at).to be_within(1.second).of(later_closed_at)
      end

      # The row tracks only the latest proposal, so this is the only record of the first close.
      it 'keeps a close after a proposal at another version replaces the row' do
        described_class.transition_for_merge_request(merge_request, :dismissed)

        described_class.record_proposal(
          project: project, merge_request: create(:merge_request, source_project: project, source_branch: 'next'),
          purl_type: 'npm', package_name: 'lodash', input_file_path: 'package.json',
          current_version: '4.17.11', target_version: '4.17.20'
        )

        expect(remediation.reload).to have_attributes(state: 'open', target_version: '4.17.20')
        expect(remediation.dismissals.pluck(:version)).to eq(['4.17.21'])
      end

      it 'records nothing for any other state' do
        expect { described_class.transition_for_merge_request(merge_request, :merged) }
          .not_to change { DependencyManagement::RemediationDismissal.count }
      end
    end
  end

  describe '.detach_from_merge_request' do
    let_it_be(:merge_request) { create(:merge_request, source_project: project) }
    let_it_be(:other_merge_request) { create(:merge_request, source_project: project, source_branch: 'other') }

    let_it_be_with_reload(:open_row) do
      create(:dependency_management_remediation, project: project, package_name: 'open', merge_request: merge_request)
    end

    let_it_be_with_reload(:dismissed_row) do
      create(:dependency_management_remediation,
        project: project, package_name: 'dismissed', merge_request: merge_request, state: :dismissed)
    end

    let_it_be_with_reload(:claimed_row) do
      create(:dependency_management_remediation,
        project: project, package_name: 'claimed', merge_request: other_merge_request)
    end

    it 'detaches only the given open rows of the merge request', :aggregate_failures do
      kept_row = create(:dependency_management_remediation,
        project: project, package_name: 'kept', merge_request: merge_request)

      described_class.detach_from_merge_request(merge_request, [open_row.id, dismissed_row.id, claimed_row.id])

      expect(open_row.reload.merge_request_id).to be_nil
      expect(kept_row.reload.merge_request_id).to eq(merge_request.id)
      expect(dismissed_row.reload.merge_request_id).to eq(merge_request.id)
      expect(claimed_row.reload.merge_request_id).to eq(other_merge_request.id)
    end
  end

  describe '.withdraw_dismissal_for_merge_request' do
    let_it_be(:merge_request) { create(:merge_request, source_project: project) }

    let_it_be_with_reload(:dismissed) do
      create(:dependency_management_remediation,
        project: project, merge_request: merge_request, state: :dismissed)
    end

    let_it_be_with_reload(:elsewhere) do
      create(:dependency_management_remediation,
        project: project, package_name: 'elsewhere', merge_request: nil, state: :dismissed)
    end

    it 'returns a dismissed row to open' do
      expect { described_class.withdraw_dismissal_for_merge_request(merge_request) }
        .to change { dismissed.reload.state }.from('dismissed').to('open')
    end

    it 'clears the dismissal date' do
      dismissed.update!(dismissed_at: 1.day.ago)

      expect { described_class.withdraw_dismissal_for_merge_request(merge_request) }
        .to change { dismissed.reload.dismissed_at }.to(nil)
    end

    context 'with rows in other states' do
      let_it_be_with_reload(:merged) do
        create(:dependency_management_remediation,
          project: project, package_name: 'merged-one', merge_request: merge_request, state: :merged)
      end

      # A merged bump has already landed, so reopening must not resurrect it.
      it 'leaves a merged row alone' do
        expect { described_class.withdraw_dismissal_for_merge_request(merge_request) }
          .not_to change { merged.reload.state }.from('merged')
      end
    end

    it 'leaves rows for other merge requests alone' do
      expect { described_class.withdraw_dismissal_for_merge_request(merge_request) }
        .not_to change { elsewhere.reload.state }.from('dismissed')
    end

    it 'deletes the close of that merge request only' do
      reopened = create(:dependency_management_remediation_dismissal, remediation: dismissed,
        merge_request: merge_request)
      earlier = create(:dependency_management_remediation_dismissal, remediation: dismissed, version: '4.17.20',
        merge_request: create(:merge_request, source_project: project, source_branch: 'earlier'))

      described_class.withdraw_dismissal_for_merge_request(merge_request)

      expect(dismissed.dismissals).to contain_exactly(earlier)
      expect(DependencyManagement::RemediationDismissal.exists?(reopened.id)).to be(false)
    end
  end

  describe '.without_installed_occurrence' do
    let_it_be(:component) { create(:sbom_component, name: 'lodash', purl_type: :npm) }
    let_it_be(:component_version) { create(:sbom_component_version, component: component, version: '4.17.11') }
    let_it_be(:remediation) { create(:dependency_management_remediation, project: project) }

    subject(:without_installed_occurrence) { described_class.without_installed_occurrence }

    def create_occurrence(**attributes)
      create(:sbom_occurrence,
        project: project, component_version: component_version, input_file_path: 'package.json', **attributes)
    end

    it 'excludes a row whose version is installed at its path' do
      create_occurrence

      expect(without_installed_occurrence).not_to include(remediation)
    end

    it 'includes a row with no occurrence' do
      expect(without_installed_occurrence).to include(remediation)
    end

    it 'includes a row whose dependency moved to another version' do
      create_occurrence(component_version: create(:sbom_component_version, component: component, version: '4.17.21'))

      expect(without_installed_occurrence).to include(remediation)
    end

    it 'includes a row whose version is installed only in another manifest' do
      create_occurrence(input_file_path: 'packages/app/package.json')

      expect(without_installed_occurrence).to include(remediation)
    end

    it 'includes a row whose version is installed only in another project' do
      create_occurrence(project: create(:project))

      expect(without_installed_occurrence).to include(remediation)
    end

    it 'includes a row whose version is installed only under another package name' do
      other_component = create(:sbom_component, name: 'underscore', purl_type: :npm)
      create_occurrence(component_version: create(:sbom_component_version, component: other_component,
        version: '4.17.11'))

      expect(without_installed_occurrence).to include(remediation)
    end

    it 'includes a row whose name is installed only under another purl type' do
      other_component = create(:sbom_component, name: 'lodash', purl_type: :gem)
      create_occurrence(component_version: create(:sbom_component_version, component: other_component,
        version: '4.17.11'))

      expect(without_installed_occurrence).to include(remediation)
    end

    # The writer stores an unreported path as '', while the occurrence keeps NULL.
    it 'matches a blank path to an occurrence without one' do
      root = create(:dependency_management_remediation, project: project, package_name: 'lodash', input_file_path: '',
        current_version: '4.17.11')
      create_occurrence(input_file_path: nil, source: nil)

      expect(without_installed_occurrence).not_to include(root)
    end

    # Records the key the way the merge request service and the dismissal read do.
    it 'excludes a row recorded from an installed occurrence' do
      occurrence = create_occurrence(component_version: create(:sbom_component_version, component: component,
        version: '4.17.15'))

      described_class.record_proposal(
        project: project,
        merge_request: create(:merge_request, source_project: project),
        purl_type: occurrence.purl_type,
        package_name: occurrence.component_name,
        input_file_path: occurrence.input_file_path,
        current_version: occurrence.version,
        target_version: '4.17.21'
      )
      recorded = described_class.for_occurrence(project, occurrence)

      expect(recorded).to be_present
      expect(without_installed_occurrence).not_to include(recorded)
    end
  end

  describe '.delete_open_without_live_merge_request' do
    let(:settled_before) { 1.week.ago }

    subject(:delete_rows) { described_class.delete_open_without_live_merge_request(settled_before: settled_before) }

    def merge_request_in(state, updated_at:)
      create(:merge_request, state, source_project: project, source_branch: "branch-#{SecureRandom.hex(4)}")
        .tap { |merge_request| merge_request.update_column(:updated_at, updated_at) }
    end

    def remediation_for(merge_request, state: :open, updated_at: 2.weeks.ago)
      create(:dependency_management_remediation,
        project: project, package_name: "package-#{SecureRandom.hex(4)}", merge_request: merge_request, state: state,
        updated_at: updated_at)
    end

    it 'deletes an open row whose merge request was deleted' do
      remediation = remediation_for(nil)

      expect { delete_rows }.to change { described_class.exists?(remediation.id) }.to(false)
    end

    context 'with an earlier close' do
      let(:remediation) { remediation_for(nil) }

      before do
        create(:dependency_management_remediation_dismissal, remediation: remediation)
      end

      it 'keeps the row while its dependency is installed, so the close is not deleted with it' do
        component = create(:sbom_component, name: remediation.package_name, purl_type: remediation.purl_type)
        create(:sbom_occurrence, project: project, component: component, input_file_path: remediation.input_file_path,
          component_version: create(:sbom_component_version, component: component,
            version: remediation.current_version))

        expect { delete_rows }.not_to change { described_class.exists?(remediation.id) }.from(true)
      end

      it 'deletes the row and its close once the dependency is no longer installed', :aggregate_failures do
        expect { delete_rows }.to change { described_class.exists?(remediation.id) }.to(false)
        expect(DependencyManagement::RemediationDismissal.where(remediation_id: remediation.id)).to be_empty
      end
    end

    # The loose foreign key nullifies asynchronously.
    it 'deletes an open row whose merge request is gone but not yet nullified' do
      merge_request = merge_request_in(:opened, updated_at: Time.current)
      remediation = remediation_for(merge_request)
      merge_request.delete

      expect { delete_rows }.to change { described_class.exists?(remediation.id) }.to(false)
    end

    it 'deletes open rows whose merge request closed or merged before the settle cutoff' do
      closed = remediation_for(merge_request_in(:closed, updated_at: 2.weeks.ago))
      merged = remediation_for(merge_request_in(:merged, updated_at: 2.weeks.ago))

      expect(delete_rows).to eq(2)
      expect(described_class.id_in([closed.id, merged.id])).to be_empty
    end

    # The close event that would turn it into a dismissal may not have run yet.
    it 'keeps an open row whose merge request closed after the settle cutoff' do
      remediation = remediation_for(merge_request_in(:closed, updated_at: 1.day.ago))

      expect { delete_rows }.not_to change { described_class.exists?(remediation.id) }.from(true)
    end

    it 'keeps open rows whose merge request is still open or merging, however old' do
      open = remediation_for(merge_request_in(:opened, updated_at: 1.year.ago))
      locked = remediation_for(merge_request_in(:locked, updated_at: 1.year.ago))

      expect(delete_rows).to eq(0)
      expect(described_class.id_in([open.id, locked.id]).count).to eq(2)
    end

    it 'keeps a dismissed row whose merge request is long closed' do
      remediation = remediation_for(merge_request_in(:closed, updated_at: 2.weeks.ago), state: :dismissed)

      expect { delete_rows }.not_to change { described_class.exists?(remediation.id) }.from(true)
    end

    it 'deletes every open row of a merge request that closed before the settle cutoff' do
      merge_request = merge_request_in(:closed, updated_at: 2.weeks.ago)
      remediation_for(merge_request)
      remediation_for(merge_request)

      expect(delete_rows).to eq(2)
    end

    # A recent proposal may have moved the row to a merge request the lookup did not see.
    it 'keeps an open row written after the settle cutoff even if its merge request looks long closed' do
      remediation = remediation_for(merge_request_in(:closed, updated_at: 2.weeks.ago), updated_at: 1.minute.ago)

      expect { delete_rows }.not_to change { described_class.exists?(remediation.id) }.from(true)
    end

    # A proposal that moves the row between the lookup and the delete.
    it 'keeps an open row rewritten after the lookup' do
      remediation = remediation_for(merge_request_in(:closed, updated_at: 2.weeks.ago))
      allow(::MergeRequest).to receive(:id_in).and_wrap_original do |method, *args|
        remediation.update_column(:updated_at, Time.current)
        method.call(*args)
      end

      expect { delete_rows }.not_to change { described_class.exists?(remediation.id) }.from(true)
    end

    it 'deletes only within the relation it is called on' do
      inside = remediation_for(nil)
      outside = remediation_for(nil)

      described_class.id_in(inside.id).delete_open_without_live_merge_request(settled_before: settled_before)

      expect(described_class.exists?(inside.id)).to be(false)
      expect(described_class.exists?(outside.id)).to be(true)
    end
  end

  context 'with loose foreign key on dependency_management_remediations.project_id' do
    it_behaves_like 'cleanup by a loose foreign key', on_delete: :async_delete do
      let_it_be(:parent) { create(:project) }
      let_it_be(:model) { create(:dependency_management_remediation, project: parent) }
    end
  end

  context 'with loose foreign key on dependency_management_remediations.merge_request_id' do
    # Nullify, not delete: a dismissal must survive its merge request.
    it_behaves_like 'cleanup by a loose foreign key', on_delete: :async_nullify do
      let_it_be(:parent) { create(:merge_request) }
      let_it_be(:model) do
        create(:dependency_management_remediation, project: parent.source_project, merge_request: parent)
      end
    end
  end
end
