# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Creating a pipeline with the job candidates limit', feature_category: :pipeline_composition do
  let_it_be(:project) { create(:project, :small_repo) }
  let_it_be(:user) { project.first_owner }

  let(:service) { Ci::CreatePipelineService.new(project, user, ref: 'refs/heads/master') }

  subject(:pipeline) { service.execute(:push, save_on_errors: true).payload }

  context 'with 4 job candidates of which 1 is created' do
    before do
      stub_ci_pipeline_yaml_file(<<~YAML)
        job1:
          script: echo
        job2:
          script: echo
          parallel: 3
          rules:
            - if: $CI_COMMIT_TAG
      YAML

      stub_feature_flags(ci_pipeline_job_candidates_limit_override: false)
    end

    context 'when the limit is off by default' do
      it 'creates the pipeline' do
        expect(pipeline).to be_created_successfully
        expect(pipeline.builds.map(&:name)).to contain_exactly('job1')
      end
    end

    context 'when the job candidates exceed the limit' do
      before do
        stub_application_setting(ci_max_job_candidates_per_pipeline: 3)
      end

      it 'persists a failed pipeline without jobs' do
        expect(pipeline).to be_persisted
        expect(pipeline).to be_failed
        expect(pipeline).to be_job_candidates_limit_exceeded
        expect(pipeline.statuses).to be_empty
        expect(pipeline.errors.full_messages.first)
          .to start_with('The number of jobs defined in the configuration (4) exceeds the limit of 3.')
      end

      context 'when ci_pipeline_job_candidates_limit is disabled' do
        before do
          stub_feature_flags(ci_pipeline_job_candidates_limit: false)
        end

        it 'creates the pipeline' do
          expect(pipeline).to be_created_successfully
          expect(pipeline.builds.map(&:name)).to contain_exactly('job1')
        end
      end

      context 'when the override feature flag is enabled for the root namespace' do
        before do
          stub_feature_flags(ci_pipeline_job_candidates_limit_override: project.root_namespace)
        end

        it 'creates the pipeline' do
          expect(pipeline).to be_created_successfully
          expect(pipeline.builds.map(&:name)).to contain_exactly('job1')
        end
      end
    end

    context 'when the job candidates are within the limit' do
      before do
        stub_application_setting(ci_max_job_candidates_per_pipeline: 4)
      end

      it 'creates the pipeline' do
        expect(pipeline).to be_created_successfully
        expect(pipeline.builds.map(&:name)).to contain_exactly('job1')
      end
    end
  end
end
