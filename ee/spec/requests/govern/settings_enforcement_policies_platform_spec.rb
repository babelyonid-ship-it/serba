# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Settings enforcement policies on policy-platform', feature_category: :security_policy_management do
  include Govern::FakeGlazEngineHelpers
  include Govern::SettingsGateHelpers
  include Govern::PolicyPlatformHelpers

  let_it_be(:group) { create(:group) }
  let_it_be(:organization) { group.organization }
  let_it_be(:user) { create(:user, owner_of: group) }
  let_it_be_with_reload(:project) do
    create(:project, group: group, only_allow_merge_if_pipeline_succeeds: true)
  end

  let(:block_message) { 'Keep "Pipelines must succeed" enabled. Required by compliance.' }

  # Owned by the group: PolicySet.applies? drops a policy outside the project's ancestor chain.
  let(:policy) do
    build(:policy_platform_policy,
      name: Govern::PolicyPlatform.policy_name(organization, SecureRandom.uuid),
      display_name: 'ensure-pipeline-success-on-change',
      owner_namespace_id: group.id,
      trigger_key: 'project.before_settings_update',
      mode: 'enforce',
      policy_rego: 'package governance',
      rules: [{ 'type' => 'setting_validation', 'rego' => 'package governance',
                'value' => { 'setting' => 'only_allow_merge_if_pipeline_succeeds', 'value' => true } }],
      actions: [{ 'type' => 'block', 'value' => { 'message' => block_message } }],
      violation_details: [{ 'path' => 'project.settings.only_allow_merge_if_pipeline_succeeds', 'expected' => true }])
  end

  let!(:engine) { stub_govern_glaz_engine }

  let(:client) do
    stub_policy_platform_client_for(organization) do |client|
      allow(client).to receive(:list_policies)
        .and_return(Govern::PolicyPlatform::Page.new(items: [policy], next_page_token: nil))
    end
  end

  before do
    stub_policy_store_experiment(organization)
    stub_feature_flags(policy_store_on_policy_platform: true)
    stub_policy_platform
    client

    # The gate's policy lookup puts the settings update just over the default budget.
    allow(Gitlab::QueryLimiting::Transaction).to receive(:threshold).and_return(120)

    sign_in(user)
  end

  def put_pipeline_succeeds(value)
    put project_settings_merge_requests_path(project),
      params: { project: { only_allow_merge_if_pipeline_succeeds: value } }
  end

  it 'refuses the violating change, naming the policy and keeping the stored value', :aggregate_failures do
    put_pipeline_succeeds('0')

    expect(response).to have_gitlab_http_status(:ok)
    expect(flash[:alert]).to start_with('The setting only_allow_merge_if_pipeline_succeeds is locked by the policy')
    expect(flash[:alert]).to include('ensure-pipeline-success-on-change')
    expect(flash[:alert]).to end_with(ERB::Util.html_escape(block_message))
    expect(project.reload.only_allow_merge_if_pipeline_succeeds).to be(true)
    expect(client).to have_received(:list_policies).with(hash_including(
      owner_namespace_ids: group.traversal_ids, trigger_keys: ['project.before_settings_update']))
  end

  it 'lets a compliant save through', :aggregate_failures do
    project.update!(only_allow_merge_if_pipeline_succeeds: false)

    put_pipeline_succeeds('1')

    expect(response).to redirect_to(project_settings_merge_requests_path(project))
    expect(flash[:alert]).to be_nil
    expect(project.reload.only_allow_merge_if_pipeline_succeeds).to be(true)
    expect(client).to have_received(:list_policies)
  end

  it 'refuses the change when policy-platform is unreachable, keeping the stored value', :aggregate_failures do
    allow(client).to receive(:list_policies).and_raise(Govern::PolicyPlatform::Unavailable, 'unreachable')

    put_pipeline_succeeds('0')

    expect(response).to have_gitlab_http_status(:ok)
    expect(flash[:alert]).to eq(s_('PolicyStore|Update rejected because security policies failed to evaluate.'))
    expect(project.reload.only_allow_merge_if_pipeline_succeeds).to be(true)
    expect(client).to have_received(:list_policies)
  end
end
