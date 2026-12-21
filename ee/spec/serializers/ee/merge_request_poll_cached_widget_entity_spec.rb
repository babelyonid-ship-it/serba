# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeRequestPollCachedWidgetEntity, feature_category: :merge_trains do
  using RSpec::Parameterized::TableSyntax

  let_it_be_with_refind(:project) { create(:project, :repository) }
  let_it_be(:user) { create(:user) }
  let_it_be(:target_branch) { 'feature' }

  let(:request) { double('request', current_user: user, project: project) }

  subject(:entity) { described_class.new(merge_request, request: request).as_json }

  describe 'squash fields' do
    let_it_be_with_refind(:merge_request) do
      create(
        :merge_request,
        source_project: project,
        target_project: project,
        target_branch: target_branch,
        title: 'MR title',
        description: 'MR description'
      )
    end

    context 'when branch rule squash option is defined for target branch' do
      let_it_be(:protected_branch) { create(:protected_branch, name: target_branch, project: project) }
      let_it_be_with_reload(:branch_rule_squash_option) do
        create(:branch_rule_squash_option, project: project, protected_branch: protected_branch)
      end

      where(:project_squash_option, :squash_option, :value, :readonly) do
        'default_off' | 'always'      | true  | true
        'default_on'  | 'never'       | false | true
        'never'       | 'default_on'  | false | false
        'always'      | 'default_off' | false | false
      end

      with_them do
        before do
          project.project_setting.update!(squash_option: project_squash_option)
          branch_rule_squash_option.update!(squash_option: squash_option)
        end

        it 'the key reflects the project squash option value' do
          expect(entity[:squash_on_merge]).to eq(value)
          expect(entity[:squash_readonly]).to eq(readonly)
        end
      end
    end

    context 'when no branch rule squash option exists' do
      where(:project_squash_option, :value, :readonly) do
        'always'      | true  | true
        'never'       | false | true
        'default_on'  | false | false
        'default_off' | false | false
      end

      with_them do
        before do
          project.project_setting.update!(squash_option: project_squash_option)
        end

        it 'the key reflects the project squash option value' do
          expect(entity[:squash_on_merge]).to eq(value)
          expect(entity[:squash_readonly]).to eq(readonly)
        end
      end
    end
  end

  describe 'has_related_pipeline_security_reports' do
    let_it_be(:developer) { create(:user, developer_of: project) }
    let_it_be_with_refind(:merge_request) { create(:merge_request, source_project: project, target_project: project) }

    let(:user) { developer }
    let(:scans_query) { instance_double(Security::RelatedPipelineScansFinder, exists?: false) }

    before do
      stub_licensed_features(security_dashboard: true)
    end

    context 'when the related_pipeline_security_reports_count flag is disabled' do
      before do
        stub_feature_flags(related_pipeline_security_reports_count: false)
        create(:ci_pipeline, :success, project: project, ref: merge_request.source_branch,
          sha: merge_request.diff_head_sha, head_pipeline_of: merge_request)
      end

      it 'is false without querying scans' do
        expect(Security::RelatedPipelineScansFinder).not_to receive(:new)

        expect(entity[:has_related_pipeline_security_reports]).to be(false)
      end
    end

    context 'without a head pipeline' do
      it 'is false' do
        expect(entity[:has_related_pipeline_security_reports]).to be(false)
      end
    end

    context 'with a head pipeline' do
      let_it_be(:head_pipeline) do
        create(:ci_pipeline, :success, project: project, ref: merge_request.source_branch,
          sha: merge_request.diff_head_sha, head_pipeline_of: merge_request)
      end

      before do
        allow(Security::RelatedPipelineScansFinder).to receive(:new).with(head_pipeline).and_return(scans_query)
      end

      it 'is false when the scans query finds no scans' do
        expect(entity[:has_related_pipeline_security_reports]).to be(false)
      end

      it 'is true when the scans query finds a scan' do
        allow(scans_query).to receive(:exists?).and_return(true)

        expect(entity[:has_related_pipeline_security_reports]).to be(true)
      end

      context 'when the head pipeline is blocked on a manual job' do
        before do
          manual_pipeline = create(:ci_pipeline, :blocked, project: project, ref: merge_request.source_branch,
            sha: merge_request.diff_head_sha)
          merge_request.update!(head_pipeline: manual_pipeline)
          allow(Security::RelatedPipelineScansFinder).to receive(:new).with(manual_pipeline).and_return(scans_query)
          allow(scans_query).to receive(:exists?).and_return(true)
        end

        it 'queries the scans' do
          expect(entity[:has_related_pipeline_security_reports]).to be(true)
        end
      end

      context 'when the head pipeline is active' do
        before do
          running_pipeline = create(:ci_pipeline, :running, project: project, ref: merge_request.source_branch,
            sha: merge_request.diff_head_sha)
          merge_request.update!(head_pipeline: running_pipeline)
        end

        it 'is false without querying scans' do
          expect(Security::RelatedPipelineScansFinder).not_to receive(:new)

          expect(entity[:has_related_pipeline_security_reports]).to be(false)
        end
      end

      context 'when the user cannot read security resources' do
        let(:user) { create(:user, guest_of: project) }

        it 'is false without querying scans' do
          expect(Security::RelatedPipelineScansFinder).not_to receive(:new)

          expect(entity[:has_related_pipeline_security_reports]).to be(false)
        end
      end
    end

    context 'with related pipelines on the same sha' do
      let(:related_pipeline_sources) { %i[push web api] }

      before do
        create(:ci_pipeline, :success, project: project, ref: merge_request.source_branch,
          sha: merge_request.diff_head_sha, source: :merge_request_event, merge_request: merge_request,
          head_pipeline_of: merge_request)
      end

      it 'is true and runs the same queries for 1 and for 3 related pipelines', :aggregate_failures do
        create_related_pipeline_with_scan(related_pipeline_sources.first)
        serialize_fresh_merge_request # warm up caches that are not part of the query count

        result_with_one = nil
        queries_with_one = ActiveRecord::QueryRecorder.new { result_with_one = serialize_fresh_merge_request }

        related_pipeline_sources.drop(1).each { |source| create_related_pipeline_with_scan(source) }

        result_with_three = nil
        queries_with_three = ActiveRecord::QueryRecorder.new { result_with_three = serialize_fresh_merge_request }

        expect(result_with_one[:has_related_pipeline_security_reports]).to be(true)
        expect(result_with_three[:has_related_pipeline_security_reports]).to be(true)
        expect(queries_with_three.count).to eq(queries_with_one.count)
      end

      def create_related_pipeline_with_scan(source)
        pipeline = create(:ci_pipeline, :success, project: project, ref: merge_request.source_branch,
          sha: merge_request.diff_head_sha, source: source)
        create(:security_scan, :latest_successful, scan_type: :sast, pipeline: pipeline, project: project)
      end

      def serialize_fresh_merge_request
        described_class.new(MergeRequest.find(merge_request.id), request: request).as_json
      end
    end
  end
end
