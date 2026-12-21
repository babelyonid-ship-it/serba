# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Govern::PolicyEngine::ProjectReconciliationService, feature_category: :security_policy_management do
  include ::Govern::PolicyPlatformHelpers

  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }

  # A fresh record per example: the organization caches its settings.
  let(:organization) { ::Organizations::Organization.find(project.organization_id) }
  let(:trigger) { Govern::PolicyPlatform::Vocabulary::Triggers::PROJECT_CREATED }
  let(:policy_store_unavailable) { Govern::PolicyEngine::EvaluationErrorHandling::PolicyStoreUnavailableError }
  let(:client) { stub_policy_platform_client_for(organization) }

  # Built, since the fake client cannot store the policy_rego the engine payload requires.
  let(:policy) do
    build(:policy_platform_policy, name: Govern::PolicyPlatform.policy_name(organization, SecureRandom.uuid),
      trigger_key: trigger, policy_rego: 'package governance')
  end

  include_context 'with the policy store experiment active'
  include_context 'with a stand-in policy engine'

  before do
    stub_policy_platform
    opt_organization_into_policy_store!(organization)
    allow(client).to receive(:list_policies)
      .and_return(Govern::PolicyPlatform::Page.new(items: [policy], next_page_token: nil))
  end

  def execute
    described_class.new(project: ::Project.find(project.id), trigger: trigger).execute
  end

  it 'evaluates the project against the policy that policy-platform holds', :aggregate_failures do
    expect(execute.payload).to eq(evaluated: true)

    expect(engine).to have_received(:evaluate).with(hash_including(
      trigger: trigger,
      resource: end_with("/projects/#{project.id}"),
      policies: [a_hash_including(policy_id: policy.id)]
    )).once
  end

  it 'tracks a policy-platform failure and raises, so the caller retries', :aggregate_failures do
    allow(client).to receive(:list_policies).and_raise(Govern::PolicyPlatform::Unavailable, 'platform down')

    expect(Gitlab::ErrorTracking).to receive(:track_exception)
      .with(an_instance_of(Govern::PolicyPlatform::Unavailable), trigger: trigger, subject_id: project.id)
    expect { execute }.to raise_error(policy_store_unavailable, 'platform down')
    expect(engine).not_to have_received(:evaluate)
  end
end
