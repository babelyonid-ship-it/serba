# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'SecurityScanProfileRun', feature_category: :security_testing_configuration do
  include GraphqlHelpers

  let_it_be(:project) { create(:project, :repository) }
  let_it_be(:maintainer) { create(:user, maintainer_of: project) }
  let_it_be(:developer) { create(:user, developer_of: project) }
  let_it_be(:security_manager) { create(:user, security_manager_of: project) }

  let(:current_user) { maintainer }
  let(:workflow) { create(:duo_workflows_workflow, project: project, user: maintainer) }
  let(:service_result) { ServiceResponse.success(payload: { workflow: workflow }) }
  let(:mutation) do
    graphql_mutation(:security_scan_profile_run, { project_path: project.full_path }, <<~FIELDS)
      workflow {
        id
      }
      errors
    FIELDS
  end

  def mutation_result
    graphql_mutation_response(:security_scan_profile_run)
  end

  before do
    stub_licensed_features(security_scan_profiles: true)
    allow(Security::ScanProfiles::RunService).to receive(:execute).and_return(service_result)
  end

  it 'returns the started workflow' do
    # The policy for reading a session depends on the Duo Agent Platform setup, which the service is stubbed out of.
    stub_ability(maintainer, workflow, read_duo_workflow: true)

    post_graphql_mutation(mutation, current_user: current_user)

    expect(response).to have_gitlab_http_status(:success)
    expect(Security::ScanProfiles::RunService).to have_received(:execute)
      .with(project: project, current_user: current_user)
    expect(mutation_result['workflow']['id']).to eq(workflow.to_global_id.to_s)
    expect(mutation_result['errors']).to be_empty
  end

  context 'when the request is made with an ai_workflows-scoped token' do
    let_it_be(:oauth_token) { create(:oauth_access_token, user: maintainer, scopes: [:ai_workflows]) }

    it 'returns the started workflow', :aggregate_failures do
      stub_ability(maintainer, workflow, read_duo_workflow: true)

      post_graphql_mutation(mutation, token: { oauth_access_token: oauth_token })

      expect(response).to have_gitlab_http_status(:success)
      expect(mutation_result['errors']).to be_empty
      expect(mutation_result['workflow']['id']).to eq(workflow.to_global_id.to_s)
    end
  end

  it_behaves_like 'authorizing granular token permissions for GraphQL', :apply_security_scan_profiles do
    let(:user) { current_user }
    let(:boundary_object) { project }
    let(:request) { post_graphql_mutation(mutation, token: { personal_access_token: pat }) }
  end

  context 'when the service returns an error' do
    let(:service_result) { ServiceResponse.error(message: 'No Business Logic scan profile is applied') }

    it 'returns the error and no workflow' do
      post_graphql_mutation(mutation, current_user: current_user)

      expect(mutation_result['workflow']).to be_nil
      expect(mutation_result['errors']).to eq(['No Business Logic scan profile is applied'])
    end
  end

  context 'when the user is a security manager' do
    let(:current_user) { security_manager }
    let(:workflow) { create(:duo_workflows_workflow, project: project, user: security_manager) }

    it 'runs the scan and returns the workflow' do
      stub_ability(security_manager, workflow, read_duo_workflow: true)

      post_graphql_mutation(mutation, current_user: current_user)

      expect(Security::ScanProfiles::RunService).to have_received(:execute)
        .with(project: project, current_user: current_user)
      expect(mutation_result['errors']).to be_empty
      expect(mutation_result['workflow']).to be_present
    end
  end

  context 'when the user lacks the apply_security_scan_profiles permission' do
    let(:current_user) { developer }

    it_behaves_like 'a mutation that returns a top-level access error'

    it 'does not call the service' do
      post_graphql_mutation(mutation, current_user: current_user)

      expect(Security::ScanProfiles::RunService).not_to have_received(:execute)
    end
  end

  context 'when security scan profiles are not licensed' do
    before do
      stub_licensed_features(security_scan_profiles: false)
    end

    it_behaves_like 'a mutation that returns a top-level access error'
  end
end
