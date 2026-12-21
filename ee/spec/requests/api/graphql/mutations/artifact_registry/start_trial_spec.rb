# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Starting an Artifact Registry trial', :saas, feature_category: :artifact_registry do
  include GraphqlHelpers

  let_it_be(:current_organization) { create(:organization) }
  let_it_be(:group) { create(:group, organization: current_organization) }
  let_it_be(:owner) { create(:organization_owner, organization: current_organization).user }
  let_it_be(:member) { create(:organization_user, organization: current_organization).user }

  let(:current_user) { owner }
  let(:client) { Gitlab::SubscriptionPortal::Client }
  let(:mutation) do
    graphql_mutation(:artifact_central_start_trial, {}, <<~FIELDS)
      errors
      trial { state expiresOn credits { remaining total } }
    FIELDS
  end

  let(:live_status) do
    Gitlab::SubscriptionPortal::ProductTrialResponse.new(
      state: :trial, trial_expires_at: Time.utc(2026, 12, 19, 23, 59, 59), credits_remaining: 300.0,
      credits_total: 300.0
    )
  end

  def mutation_response
    graphql_mutation_response(:artifact_central_start_trial)
  end

  before do
    allow(client).to receive_messages(
      start_product_trial: Gitlab::SubscriptionPortal::StartProductTrialResponse.new(success: true),
      product_trial: live_status,
      expire_product_trial_cache: nil
    )
  end

  it 'starts the trial and returns it' do
    post_graphql_mutation(mutation, current_user: current_user)

    expect(mutation_response).to eq(
      'errors' => [],
      'trial' => {
        'state' => 'ACTIVE',
        'expiresOn' => '2026-12-19',
        'credits' => { 'remaining' => 300.0, 'total' => 300.0 }
      }
    )
  end

  context 'when CustomersDot refuses the subscription' do
    before do
      allow(client).to receive(:start_product_trial).and_return(
        Gitlab::SubscriptionPortal::StartProductTrialResponse.new(success: false, error_code: :ineligible)
      )
    end

    it 'returns the refusal in errors', :aggregate_failures do
      post_graphql_mutation(mutation, current_user: current_user)

      expect(mutation_response['trial']).to be_nil
      expect(mutation_response['errors']).to contain_exactly(
        a_string_including('This subscription cannot start an Artifact Registry trial')
      )
    end
  end

  context 'when CustomersDot creates the trial but the read fails' do
    before do
      allow(client).to receive(:product_trial)
        .and_raise(Gitlab::SubscriptionPortal::ProductTrialResponse::UnavailableError, 'down')
    end

    it 'returns no errors and no trial, so the caller reads it again' do
      post_graphql_mutation(mutation, current_user: current_user)

      expect(mutation_response).to eq('errors' => [], 'trial' => nil)
    end
  end

  context 'when CustomersDot fails' do
    before do
      allow(client).to receive(:start_product_trial)
        .and_raise(Gitlab::SubscriptionPortal::StartProductTrialResponse::Error, 'HTTP 500')
    end

    it 'returns the outage in errors', :aggregate_failures do
      post_graphql_mutation(mutation, current_user: current_user)

      expect(mutation_response['trial']).to be_nil
      expect(mutation_response['errors']).to contain_exactly(a_string_including('not available right now'))
    end
  end

  context 'on GitLab Self-Managed', saas: false do
    let_it_be(:admin) { create(:admin) }

    before do
      stub_saas_features(gitlab_com_subscriptions: false)
      create_current_license(cloud_licensing_enabled: true)
      stub_application_setting(uuid: 'instance-uuid')
    end

    it 'lets an administrator start the instance trial and read its credits', :enable_admin_mode do
      post_graphql_mutation(mutation, current_user: admin)

      expect(mutation_response).to include(
        'errors' => [], 'trial' => a_hash_including('credits' => { 'remaining' => 300.0, 'total' => 300.0 })
      )
    end

    context 'when the user is an organization owner but not an administrator' do
      it_behaves_like 'a mutation that returns a top-level access error'
    end
  end

  context 'when the user is not an organization owner' do
    let(:current_user) { member }

    it_behaves_like 'a mutation that returns a top-level access error'

    it 'does not call CustomersDot' do
      post_graphql_mutation(mutation, current_user: current_user)

      expect(client).not_to have_received(:start_product_trial)
    end
  end

  context 'when the artifact_registry_trial flag is disabled' do
    before do
      stub_feature_flags(artifact_registry_trial: false)
    end

    it_behaves_like 'a mutation that returns a top-level access error'
  end

  context 'when the artifact_registry_ui flag is disabled' do
    before do
      stub_feature_flags(artifact_registry_ui: false)
    end

    it_behaves_like 'a mutation that returns a top-level access error'
  end

  it_behaves_like 'authorizing granular token permissions for GraphQL',
    %i[start_artifact_central_trial read_artifact_central_trial] do
    let(:user) { owner }
    let(:boundary_object) { :instance }
    let(:request) { post_graphql_mutation(mutation, token: { personal_access_token: pat }) }

    context 'when the token lacks the payload type permission' do
      let(:pat) do
        create(:granular_pat, user: user, boundary: boundary, permissions: ['start_artifact_registry_trial'])
      end

      let(:message) { 'Artifact Central Trial: Read' }

      it_behaves_like 'denying access'

      it 'does not start the trial in CustomersDot' do
        request

        expect(client).not_to have_received(:start_product_trial)
      end
    end
  end

  # The shared example only checks that the payload is present, which `{ errors: [], trial: nil }` passes.
  context 'when a granular token holds both permissions' do
    let(:pat) do
      create(:granular_pat, user: owner, boundary: ::Authz::Boundary.for(:instance),
        permissions: %w[start_artifact_registry_trial read_artifact_registry_trial])
    end

    it 'returns the started trial' do
      post_graphql_mutation(mutation, token: { personal_access_token: pat })

      expect(mutation_response['trial']).to include('state' => 'ACTIVE')
    end
  end
end
