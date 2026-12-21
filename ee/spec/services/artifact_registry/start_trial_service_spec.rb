# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ArtifactRegistry::StartTrialService, :aggregate_failures, :saas, feature_category: :artifact_registry do
  let_it_be(:organization) { create(:organization) }
  let_it_be(:group) { create(:group, organization: organization) }
  let_it_be(:owner) { create(:organization_owner, organization: organization).user }
  let_it_be(:member) { create(:organization_user, organization: organization).user }

  let(:current_user) { owner }
  let(:client) { Gitlab::SubscriptionPortal::Client }
  let(:started) { Gitlab::SubscriptionPortal::StartProductTrialResponse.new(success: true) }
  let(:live_status) do
    Gitlab::SubscriptionPortal::ProductTrialResponse.new(state: :trial, credits_remaining: 300.0,
      trial_expires_at: 30.days.from_now)
  end

  subject(:result) { described_class.new(organization: organization, current_user: current_user).execute }

  before do
    allow(client).to receive_messages(start_product_trial: started, product_trial: live_status,
      expire_product_trial_cache: nil)
  end

  it 'starts the trial of the billing anchor group and returns the live status', :aggregate_failures do
    expect(result).to be_success
    expect(result.payload[:status]).to eq(live_status)
    expect(client).to have_received(:start_product_trial)
      .with(trial_type: :artifact_registry, namespace_id: group.id)
    expect(client).to have_received(:expire_product_trial_cache)
      .with(trial_type: :artifact_registry, namespace_id: group.id)
    expect(client).to have_received(:product_trial).with(trial_type: :artifact_registry, namespace_id: group.id)
  end

  it 'tracks the started event and writes no audit event on GitLab.com' do
    expect(Gitlab::Audit::Auditor).not_to receive(:audit)

    expect { result }
      .to trigger_internal_events('artifact_registry_trial_started')
      .with(user: owner, namespace: group)
      .and increment_usage_metrics(
        'counts.count_total_artifact_registry_trial_started_monthly',
        'counts.count_total_artifact_registry_trial_started_weekly',
        'counts.count_total_artifact_registry_trial_started'
      )
      .and not_trigger_internal_events('artifact_registry_trial_start_failed')
  end

  context 'when CustomersDot creates the trial but the read fails' do
    before do
      allow(client).to receive(:product_trial)
        .and_raise(Gitlab::SubscriptionPortal::ProductTrialResponse::UnavailableError, 'down')
    end

    it 'records the new trial and succeeds without a status', :aggregate_failures do
      expect { result }
        .to trigger_internal_events('artifact_registry_trial_started')
        .with(user: owner, namespace: group)
        .and not_trigger_internal_events('artifact_registry_trial_start_failed')

      expect(result).to be_success
      expect(result.payload[:status]).to be_nil
    end
  end

  context 'when CustomersDot creates the trial but does not report it as active yet' do
    let(:live_status) { Gitlab::SubscriptionPortal::ProductTrialResponse.new(state: :trial_eligible) }

    it 'records the new trial and succeeds without a status', :aggregate_failures do
      expect { result }
        .to trigger_internal_events('artifact_registry_trial_started')
        .with(user: owner, namespace: group)
        .and not_trigger_internal_events('artifact_registry_trial_start_failed')

      expect(result).to be_success
      expect(result.payload[:status]).to be_nil
    end

    it 'expires the cached read again, so the next status read reaches CustomersDot' do
      result

      expect(client).to have_received(:expire_product_trial_cache)
        .with(trial_type: :artifact_registry, namespace_id: group.id).twice
    end
  end

  context 'when a trial already exists' do
    let(:started) do
      Gitlab::SubscriptionPortal::StartProductTrialResponse.new(success: false, error_code: :trial_already_active)
    end

    it 'returns the active trial without a started event' do
      expect { result }.not_to trigger_internal_events('artifact_registry_trial_started')

      expect(result).to be_success
    end

    context 'when that trial ended' do
      let(:live_status) { Gitlab::SubscriptionPortal::ProductTrialResponse.new(state: :expired) }

      it 'fails with trial_ended' do
        expect { result }
          .to trigger_internal_events('artifact_registry_trial_start_failed')
          .with(user: owner, namespace: group, additional_properties: { label: 'trial_ended' })

        expect(result.reason).to eq(:trial_ended)
        expect(result.message).to include('The Artifact Registry trial has ended')
      end
    end

    context 'when that trial is not active but has not ended' do
      let(:live_status) { Gitlab::SubscriptionPortal::ProductTrialResponse.new(state: :ineligible) }

      it 'fails with unavailable' do
        expect { result }
          .to trigger_internal_events('artifact_registry_trial_start_failed')
          .with(user: owner, namespace: group, additional_properties: { label: 'unavailable' })

        expect(result.reason).to eq(:unavailable)
      end
    end

    context 'when the read after it fails' do
      before do
        allow(client).to receive(:product_trial)
          .and_raise(Gitlab::SubscriptionPortal::ProductTrialResponse::UnavailableError, 'down')
      end

      it 'fails with unavailable instead of a silent success', :aggregate_failures do
        expect { result }
          .to trigger_internal_events('artifact_registry_trial_start_failed')
          .with(user: owner, namespace: group, additional_properties: { label: 'unavailable' })
          .and not_trigger_internal_events('artifact_registry_trial_started')

        expect(result).to be_error
        expect(result.reason).to eq(:unavailable)
      end
    end
  end

  context 'when CustomersDot refuses the subscription' do
    let(:started) do
      Gitlab::SubscriptionPortal::StartProductTrialResponse.new(
        success: false, error_code: :ineligible, refusal_codes: %w[subscription_not_allowed]
      )
    end

    it 'fails with ineligible and keeps the CustomersDot reason in the event only', :aggregate_failures do
      expect { result }
        .to trigger_internal_events('artifact_registry_trial_start_failed')
        .with(user: owner, namespace: group,
          additional_properties: { label: 'ineligible', property: 'subscription_not_allowed' })
        .and increment_usage_metrics(
          'counts.count_total_artifact_registry_trial_start_failed_monthly',
          'counts.count_total_artifact_registry_trial_start_failed_weekly',
          'counts.count_total_artifact_registry_trial_start_failed'
        )

      expect(result.reason).to eq(:ineligible)
      expect(result.message).not_to include('subscription_not_allowed')
      expect(client).not_to have_received(:product_trial)
    end
  end

  context 'when CustomersDot refuses with another known code' do
    using RSpec::Parameterized::TableSyntax

    where(:error_message, :property) do
      'plan_not_eligible'                        | 'plan_not_eligible'
      'subscription_not_active'                  | 'subscription_not_active'
      'online_cloud_license_required'            | 'online_cloud_license_required'
      'self_serve_not_offered'                   | 'self_serve_not_offered'
      'trial_not_configured'                     | 'trial_not_configured'
      'Trial provisioning is currently disabled' | 'feature_not_enabled'
    end

    with_them do
      let(:started) do
        Gitlab::SubscriptionPortal::StartProductTrialResponse.new(
          success: false, error_code: :ineligible, refusal_codes: [error_message]
        )
      end

      it 'records the CustomersDot reason' do
        expect { result }
          .to trigger_internal_events('artifact_registry_trial_start_failed')
          .with(user: owner, namespace: group, additional_properties: { label: 'ineligible', property: property })
      end
    end
  end

  context 'when CustomersDot sends a refusal that is not a known code' do
    let(:started) do
      Gitlab::SubscriptionPortal::StartProductTrialResponse.new(
        success: false, error_code: :ineligible, refusal_codes: ['Subscription A-S0001 for jane@example.com']
      )
    end

    it 'records other as the CustomersDot reason' do
      expect { result }
        .to trigger_internal_events('artifact_registry_trial_start_failed')
        .with(user: owner, namespace: group, additional_properties: { label: 'ineligible', property: 'other' })
    end
  end

  context 'when CustomersDot refuses without a reason' do
    let(:started) { Gitlab::SubscriptionPortal::StartProductTrialResponse.new(success: false, error_code: :ineligible) }

    it 'records ineligible as the CustomersDot reason' do
      expect { result }
        .to trigger_internal_events('artifact_registry_trial_start_failed')
        .with(user: owner, namespace: group, additional_properties: { label: 'ineligible', property: 'ineligible' })
    end
  end

  context 'when CustomersDot does not know the namespace' do
    let(:started) { Gitlab::SubscriptionPortal::StartProductTrialResponse.new(success: false, error_code: :not_found) }

    it 'fails with ineligible and records not_found as the CustomersDot reason' do
      expect { result }
        .to trigger_internal_events('artifact_registry_trial_start_failed')
        .with(user: owner, namespace: group, additional_properties: { label: 'ineligible', property: 'not_found' })

      expect(result.reason).to eq(:ineligible)
    end
  end

  context 'when CustomersDot fails' do
    let(:error) { Gitlab::SubscriptionPortal::StartProductTrialResponse::Error.new('HTTP 500') }

    before do
      allow(client).to receive(:start_product_trial).and_raise(error)
    end

    it 'tracks the error and fails with unavailable', :aggregate_failures do
      expect(Gitlab::ErrorTracking).to receive(:track_exception).with(error, organization_id: organization.id)

      expect { result }
        .to trigger_internal_events('artifact_registry_trial_start_failed')
        .with(user: owner, namespace: group, additional_properties: { label: 'unavailable' })

      expect(result.reason).to eq(:unavailable)
    end
  end

  context 'when the organization has several top-level groups' do
    let_it_be(:organization) { create(:organization) }
    let_it_be(:owner) { create(:organization_owner, organization: organization).user }

    before_all do
      create_list(:group, 2, organization: organization)
    end

    it 'fails with the anchor reason without calling CustomersDot', :aggregate_failures do
      expect { result }
        .to trigger_internal_events('artifact_registry_trial_start_failed')
        .with(user: owner, additional_properties: { label: 'multiple_billing_anchors' })

      expect(result.reason).to eq(:multiple_billing_anchors)
      expect(result.message).to eq(s_('ArtifactRegistry|Organization has more than one top-level group.'))
      expect(client).not_to have_received(:start_product_trial)
    end
  end

  context 'when the user is not an organization owner' do
    let(:current_user) { member }

    it 'fails with forbidden without an event or a CustomersDot call', :aggregate_failures do
      expect { result }.not_to trigger_internal_events('artifact_registry_trial_start_failed')

      expect(result.reason).to eq(:forbidden)
      expect(client).not_to have_received(:start_product_trial)
    end
  end

  context 'on GitLab Self-Managed', saas: false do
    let_it_be(:admin) { create(:admin) }

    let(:current_user) { admin }

    before do
      stub_saas_features(gitlab_com_subscriptions: false)
      create_current_license(cloud_licensing_enabled: true)
      stub_application_setting(uuid: 'instance-uuid')
    end

    it 'starts the instance trial and writes an audit event', :enable_admin_mode, :aggregate_failures do
      expect(Gitlab::Audit::Auditor).to receive(:audit).with(hash_including(
        name: 'artifact_registry_instance_trial_start', author: admin
      ))

      expect { result }
        .to trigger_internal_events('artifact_registry_trial_started')
        .with(user: admin)

      expect(result).to be_success
      expect(client).to have_received(:start_product_trial)
        .with(trial_type: :artifact_registry, instance_id: 'instance-uuid')
    end

    context 'with any number of top-level groups' do
      let_it_be(:organization) { create(:organization) }

      where(:group_count) { [0, 2] }

      with_them do
        before do
          create_list(:group, group_count, organization: organization)
        end

        it 'starts the instance trial', :enable_admin_mode, :aggregate_failures do
          expect(result).to be_success
          expect(client).to have_received(:start_product_trial)
            .with(trial_type: :artifact_registry, instance_id: 'instance-uuid')
        end
      end
    end

    context 'when writing the audit event fails' do
      before do
        allow(Gitlab::Audit::Auditor).to receive(:audit).and_raise(StandardError, 'audit failed')
      end

      it 'still starts the trial and tracks the error', :enable_admin_mode, :aggregate_failures do
        expect(Gitlab::ErrorTracking).to receive(:track_exception).with(an_instance_of(StandardError),
          organization_id: organization.id)

        expect(result).to be_success
      end
    end

    context 'when the instance has no UUID' do
      before do
        stub_application_setting(uuid: nil)
      end

      it 'fails with unavailable without calling CustomersDot', :enable_admin_mode, :aggregate_failures do
        expect(result.reason).to eq(:unavailable)
        expect(result.message).to include('not available right now')
        expect(client).not_to have_received(:start_product_trial)
      end
    end

    context 'when the user is an organization owner but not an administrator' do
      let(:current_user) { owner }

      it 'fails with forbidden' do
        expect(result.reason).to eq(:forbidden)
      end
    end
  end
end
