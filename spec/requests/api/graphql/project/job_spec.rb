# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Query.project.job', feature_category: :continuous_integration do
  include GraphqlHelpers

  let_it_be(:project) { create(:project) }
  let_it_be(:user) { create(:user) }

  let(:job) { create(:ci_build, project: project, name: 'GQL test job') }

  let(:query) do
    <<~QUERY
    {
      project(fullPath: "#{project.full_path}") {
        job(id: "#{job.to_global_id}") {
          name
        }
      }
    }
    QUERY
  end

  context 'when the user can read jobs on the project' do
    before_all do
      project.add_developer(user)
    end

    it 'returns the job that matches the given ID' do
      post_graphql(query, current_user: user)

      expect(graphql_data.dig('project', 'job', 'name')).to eq('GQL test job')
    end

    context 'when no job matches the given ID' do
      let(:job) { create(:ci_build, project: create(:project), name: 'Job from another project') }

      it 'returns null' do
        post_graphql(query, current_user: user)

        expect(graphql_data.dig('project', 'job')).to be_nil
      end
    end
  end

  describe 'trace size' do
    let_it_be(:job) { create(:ci_build, :trace_artifact, project: project) }
    let_it_be(:other_job) { create(:ci_build, :trace_artifact, project: project) }

    let(:query) do
      <<~QUERY
      {
        project(fullPath: "#{project.full_path}") {
          job(id: "#{job.to_global_id}") {
            trace { size }
          }
        }
      }
      QUERY
    end

    context 'when the user can read jobs on the project' do
      before_all do
        project.add_developer(user)
      end

      it 'returns the size of the job trace in bytes' do
        post_graphql(query, current_user: user)

        expect(graphql_data.dig('project', 'job', 'trace', 'size')).to eq(job.job_artifacts_trace.size.to_s)
      end

      context 'when the size is requested for more than one job' do
        let(:query) do
          <<~QUERY
          {
            project(fullPath: "#{project.full_path}") {
              first: job(id: "#{job.to_global_id}") {
                trace { size }
              }
              second: job(id: "#{other_job.to_global_id}") {
                trace { size }
              }
            }
          }
          QUERY
        end

        it 'returns an error' do
          post_graphql(query, current_user: user)

          expect_graphql_errors_to_include [/"size" field can be requested only for 1 CiJobTrace\(s\) at a time./]
        end
      end
    end

    context 'when the user cannot read jobs on the project' do
      it 'does not return the size' do
        post_graphql(query, current_user: user)

        expect(graphql_data.dig('project', 'job')).to be_nil
      end
    end
  end

  context 'when the user cannot read jobs on the project' do
    it 'returns null' do
      post_graphql(query, current_user: user)

      expect(graphql_data.dig('project', 'job')).to be_nil
    end
  end
end
