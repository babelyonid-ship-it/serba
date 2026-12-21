# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeRequestPollWidgetEntity, feature_category: :merge_trains do
  include ProjectForksHelper
  using RSpec::Parameterized::TableSyntax

  # `freeze: false` required: examples mutate `project` and `resource`
  # in-memory without persisting (e.g. `allow(resource).to receive(...)`,
  # `resource.mark_as_*`, stubbed `project.project_setting`). `let_it_be_with_reload`
  # would reload from the DB between examples and discard those in-memory
  # changes, so these subjects must stay unfrozen (see gitlab-org/gitlab#602925).
  let_it_be(:project, freeze: false)  { create :project, :repository }
  let_it_be(:resource, freeze: false) { create(:merge_request, source_project: project, target_project: project) }
  let_it_be(:user)     { create(:user) }

  let(:request) { double('request', current_user: user, project: project) }
  let(:options) { {} }

  subject do
    described_class.new(resource, { request: request }.merge(options)).as_json
  end

  it { is_expected.to include(ff_only_enabled: false) }
  it { is_expected.to include(ff_merge_possible: false) }
  it { is_expected.to include(show_automatic_rebase_info: false) }

  describe '#show_automatic_rebase_info' do
    before do
      allow(project.project_setting).to receive(:automatic_rebase_enabled?).and_return(true)
    end

    context 'when source branch has diverged from target' do
      before do
        allow(resource).to receive_messages(open?: true, diverged_from_target_branch?: true)
      end

      it { is_expected.to include(show_automatic_rebase_info: true) }

      context 'when merge trains are enabled' do
        before do
          allow(project).to receive(:merge_trains_enabled?).and_return(true)
        end

        it { is_expected.to include(show_automatic_rebase_info: false) }
      end
    end

    context 'when source branch has not diverged from target' do
      before do
        allow(resource).to receive_messages(open?: true, diverged_from_target_branch?: false)
      end

      it { is_expected.to include(show_automatic_rebase_info: false) }
    end
  end

  it { is_expected.to include(retargeted: false) }

  describe 'current_user can_create_issue' do
    context 'when the user is a guest' do
      let_it_be(:guest) { create(:user, guest_of: project) }

      let(:request) { double('request', current_user: guest, project: project) }

      it { expect(subject[:current_user][:can_create_issue]).to be(true) }
    end

    context 'when the user is not a member of the private project' do
      it { expect(subject[:current_user][:can_create_issue]).to be(false) }
    end
  end

  describe 'auto merge' do
    before_all do
      project.add_maintainer(user)
    end

    context 'when auto merge is enabled' do
      let(:resource) { create(:merge_request, :merge_when_checks_pass) }

      it 'returns auto merge related information' do
        expect(subject[:auto_merge_strategy]).to eq('merge_when_checks_pass')
      end
    end

    context 'when auto merge is not enabled' do
      let(:resource) { create(:merge_request) }

      it 'returns auto merge related information' do
        expect(subject[:auto_merge_strategy]).to be_nil
      end
    end

    context 'when head pipeline is running' do
      before do
        create(:ci_pipeline, :running, project: project, ref: resource.source_branch, sha: resource.diff_head_sha)
        resource.update_head_pipeline
      end

      it 'returns available auto merge strategies' do
        expect(subject[:available_auto_merge_strategies]).to eq(%w[merge_when_checks_pass])
      end
    end

    describe 'squash defaults for projects' do
      where(:squash_option, :value, :readonly) do
        'always'      | true  | true
        'never'       | false | true
        'default_on'  | false | false
        'default_off' | false | false
      end

      with_them do
        before do
          project.project_setting.update!(squash_option: squash_option)
        end

        it 'the key reflects the correct value' do
          expect(subject[:squash_on_merge]).to eq(value)
          expect(subject[:squash_readonly]).to eq(readonly)
        end
      end
    end

    context 'when head pipeline is finished' do
      before do
        create(:ci_pipeline, :success, project: project, ref: resource.source_branch, sha: resource.diff_head_sha)
        resource.update_head_pipeline
      end

      it 'returns available auto merge strategies' do
        expect(subject[:available_auto_merge_strategies]).to be_empty
      end
    end
  end

  describe 'pipeline' do
    let!(:pipeline) { create(:ci_pipeline, project: project, ref: resource.source_branch, sha: resource.source_branch_sha, head_pipeline_of: resource) }

    before do
      stub_ability(user, pipeline, read_pipeline: result)
    end

    context 'when user has access to pipelines' do
      let(:result) { true }

      context 'when is up to date' do
        let(:req) { double('request', current_user: user, project: project) }

        it 'does not return pipeline' do
          expect(subject[:pipeline]).to be_nil
        end

        it 'returns ci_status' do
          expect(subject[:ci_status]).to eq('pending')
        end
      end

      context 'when is not up to date' do
        it 'returns nil' do
          pipeline.update!(sha: "not up to date")

          expect(subject[:pipeline]).to be_nil
        end
      end
    end

    context 'when user does not have access to pipelines' do
      let(:result) { false }
      let(:req) { double('request', current_user: user, project: project) }

      it 'does not return ci_status' do
        expect(subject[:ci_status]).to be_nil
      end
    end
  end

  describe '#builds_with_coverage' do
    it 'serializes the builds with coverage' do
      allow(resource).to receive(:head_pipeline_builds_with_coverage).and_return(
        [
          double(name: 'rspec', coverage: 91.5),
          double(name: 'jest', coverage: 94.1)
        ])

      result = subject[:builds_with_coverage]

      expect(result).to eq(
        [
          { name: 'rspec', coverage: 91.5 },
          { name: 'jest', coverage: 94.1 }
        ])
    end
  end

  describe 'pipeline_coverage_delta' do
    it 'does not compute the coverage delta on every poll' do
      expect(resource).not_to receive(:pipeline_coverage_delta)

      subject
    end
  end
end
