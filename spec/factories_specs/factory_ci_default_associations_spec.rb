# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Factory default associations for CI records', feature_category: :tooling do
  row = FactoryDefaults::Row

  it_behaves_like 'factory default associations', [
    *%i[
      ci_build ci_stage ci_job_artifact ci_workload generic_commit_status ci_running_build managed_resource
    ].map do |factory|
      row.new(factory: factory, skip: :project, passed: { project: :project }, strategies: %i[create])
    end,
    *{
      ci_build_report_result: :build,
      ci_pipeline_metadata: :pipeline,
      ci_daily_build_group_report_result: :last_pipeline
    }.map do |factory, association|
      row.new(
        factory: factory, skip: :project, passed: { project: :project },
        expected: ->(project, _) { { project: project, association => an_object_having_attributes(project: project) } },
        strategies: %i[create]
      )
    end,
    row.new(
      factory: :ci_pending_build, skip: :project, passed: { project: :project },
      expected: ->(project, _) { { project: project, build: an_object_having_attributes(project: project) } },
      strategies: %i[create]
    ),
    row.new(
      factory: :ci_pipeline_artifact, skip: :project, passed: { project: :project },
      expected: ->(project, _) { { project: project, pipeline: an_object_having_attributes(project: project) } },
      strategies: %i[create]
    ),
    row.new(
      factory: :ci_pipeline_schedule_input, skip: :project, passed: { project: :project },
      expected: ->(project, _) {
        { project: project, pipeline_schedule: an_object_having_attributes(project: project) }
      },
      strategies: %i[create]
    )
  ]

  describe ':ci_build with the :triggered trait' do
    it 'builds the triggered pipeline in the passed project', :aggregate_failures do
      project = create(:project)
      job = nil

      expect { job = create(:ci_build, :triggered, project: project) }.not_to change { Project.count }

      expect(job.pipeline.project).to eq(project)
      expect(job.pipeline.trigger).to be_present
    end
  end

  describe ':ci_pipeline_artifact with a :unlocked pipeline' do
    %i[unlocked artifact_unlocked].each do |trait|
      it "builds the pipeline in the passed project with :#{trait}", :aggregate_failures do
        project = create(:project)
        artifact = nil

        expect { artifact = create(:ci_pipeline_artifact, trait, project: project) }.not_to change { Project.count }

        expect(artifact.pipeline.project).to eq(project)
        expect(artifact.pipeline).to be_unlocked
      end
    end
  end
end
