# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'query a single terraform state', feature_category: :infrastructure_as_code do
  include GraphqlHelpers
  include ::API::Helpers::RelatedResourcesHelpers

  let_it_be(:terraform_state) { create(:terraform_state, :with_version, :locked) }

  let(:latest_version) { terraform_state.latest_version }
  let(:project) { terraform_state.project }
  let(:current_user) { project.creator }
  let(:data) { graphql_data.dig('project', 'terraformState') }

  let(:query) do
    graphql_query_for(
      :project,
      { fullPath: project.full_path },
      query_graphql_field(
        :terraformState,
        { name: terraform_state.name },
        %(
          id
          name
          lockedAt
          createdAt
          updatedAt

          latestVersion {
            id
            serial
            createdAt
            updatedAt

            createdByUser {
              id
            }

            job {
              name
            }
          }

          lockedByUser {
            id
          }
        )
      )
    )
  end

  before do
    post_graphql(query, current_user: current_user)
  end

  it_behaves_like 'authorizing granular token permissions for GraphQL', [:read_project, :read_terraform_state] do
    let(:user) { create(:user, maintainer_of: project) }
    let(:boundary_object) { project }
    let(:request) do
      post_graphql(
        graphql_query_for(:project, { fullPath: project.full_path },
          query_graphql_field(:terraformState, { name: terraform_state.name }, 'id name')),
        token: { personal_access_token: pat }
      )
    end
  end

  it_behaves_like 'authorizing granular token permissions for GraphQL', [:read_project, :read_terraform_state] do
    let(:user) { create(:user, maintainer_of: project) }
    let(:boundary_object) { project }
    let(:request) do
      post_graphql(
        graphql_query_for(:project, { fullPath: project.full_path },
          query_graphql_field(:terraformState, { name: terraform_state.name },
            query_graphql_field(:latestVersion, {}, 'id'))),
        token: { personal_access_token: pat }
      )
    end
  end

  it_behaves_like 'a working graphql query'

  it 'returns terraform state data' do
    expect(data).to match a_graphql_entity_for(
      terraform_state,
      :name,
      'lockedAt' => terraform_state.locked_at.iso8601,
      'createdAt' => terraform_state.created_at.iso8601,
      'updatedAt' => terraform_state.updated_at.iso8601,
      'lockedByUser' => a_graphql_entity_for(terraform_state.locked_by_user),
      'latestVersion' => a_graphql_entity_for(
        latest_version,
        'serial' => eq(latest_version.version),
        'createdAt' => eq(latest_version.created_at.iso8601),
        'updatedAt' => eq(latest_version.updated_at.iso8601),
        'createdByUser' => a_graphql_entity_for(latest_version.created_by_user),
        'job' => { 'name' => eq(latest_version.build.name) }
      )
    )
  end

  context 'unauthorized users' do
    let(:current_user) { nil }

    it { expect(data).to be_nil }
  end

  context 'when the version was created by a job with inputs' do
    let_it_be(:developer) { create(:user, developer_of: terraform_state.project) }

    let(:current_user) { developer }
    let(:build) { latest_version.build }
    let(:version_job) { data.dig('latestVersion', 'job') }
    let(:direct_job) { graphql_data.dig('project', 'job') }

    let(:query) do
      graphql_query_for(
        :project,
        { fullPath: project.full_path },
        <<~FIELDS
          job(id: "#{build.to_global_id}") { name }
          terraformState(name: "#{terraform_state.name}") {
            latestVersion {
              job {
                name
                inputs { name value }
              }
            }
          }
        FIELDS
      )
    end

    before_all do
      create(:ci_job_input, job: terraform_state.latest_version.build, name: 'environment', value: 'production')
    end

    context 'when CI/CD is enabled' do
      it 'returns the job and its inputs through both paths', :aggregate_failures do
        expect(direct_job).to eq('name' => build.name)
        expect(version_job).to eq(
          'name' => build.name,
          'inputs' => [{ 'name' => 'environment', 'value' => 'production' }]
        )
      end
    end

    context 'when CI/CD is disabled' do
      before_all do
        ProjectFeature.where(project_id: terraform_state.project_id).update_all(builds_access_level: ProjectFeature::DISABLED)
      end

      it 'still returns the Terraform state version' do
        expect(data['latestVersion']).to be_present
      end

      it 'hides the job from the direct job query' do
        expect(direct_job).to be_nil
      end

      it 'hides the job from the Terraform state version' do
        expect(version_job).to be_nil
      end
    end

    context 'when the job belongs to another project' do
      let_it_be(:other_build) { create(:ci_build) }

      before_all do
        Terraform::StateVersion.where(id: terraform_state.latest_version.id).update_all(ci_build_id: other_build.id)
      end

      it 'hides the job when the user cannot read jobs in that project' do
        expect(version_job).to be_nil
      end

      context 'when the user can read jobs in that project' do
        before_all do
          other_build.project.add_developer(developer)
        end

        it 'returns the job' do
          expect(version_job).to include('name' => other_build.name)
        end
      end
    end
  end
end
