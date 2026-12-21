# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ArtifactRegistry::Trial, :aggregate_failures, feature_category: :artifact_registry do
  let_it_be(:organization) { create(:organization) }

  let(:cdot_status) { Gitlab::SubscriptionPortal::ProductTrialResponse.new(state: :trial_eligible) }

  subject(:status) { described_class.new(organization).status }

  before do
    allow(Gitlab::SubscriptionPortal::Client).to receive(:product_trial).and_return(cdot_status)
  end

  describe '#status' do
    context 'on GitLab.com', :saas do
      context 'when the organization has one top-level group' do
        let_it_be(:group) { create(:group, organization: organization) }

        it 'reads the trial of the billing anchor group', :aggregate_failures do
          expect(status).to be_success
          expect(status.payload[:status]).to eq(cdot_status)
          expect(Gitlab::SubscriptionPortal::Client).to have_received(:product_trial).with(
            trial_type: :artifact_registry, timeout: described_class::STATUS_HTTP_TIMEOUT_SECONDS,
            namespace_id: group.id
          )
        end

        context 'when CustomersDot is unavailable' do
          let(:logger) { instance_double(ArtifactRegistry::Logger, warn: nil) }

          before do
            allow(ArtifactRegistry::Logger).to receive(:build).and_return(logger)
            allow(Gitlab::SubscriptionPortal::Client).to receive(:product_trial).and_raise(error)
          end

          shared_examples 'logs without tracking the error' do |http_status|
            it 'logs the status and organization and returns unavailable', :aggregate_failures do
              expect(Gitlab::ErrorTracking).not_to receive(:track_exception)

              expect(status).to be_error
              expect(status.reason).to eq(:unavailable)
              expect(logger).to have_received(:warn).with(
                Labkit::Fields::CLASS_NAME => described_class.name,
                Labkit::Fields::LOG_MESSAGE => 'CustomersDot unavailable',
                Labkit::Fields::GL_ORGANIZATION_ID => organization.id,
                Labkit::Fields::HTTP_STATUS_CODE => http_status,
                Labkit::Fields::ERROR_TYPE => error.class.name,
                Labkit::Fields::ERROR_MESSAGE => error.message
              )
            end
          end

          context 'when CustomersDot answers with HTTP 503' do
            let(:error) do
              Gitlab::SubscriptionPortal::ProductTrialResponse::UnavailableError.new(
                'CDot unavailable: HTTP 503', cdot_status: 503
              )
            end

            it_behaves_like 'logs without tracking the error', 503
          end

          context 'when the request gets no reply' do
            let(:error) { Gitlab::SubscriptionPortal::ProductTrialResponse::UnavailableError.new('execution expired') }

            it_behaves_like 'logs without tracking the error', nil
          end
        end

        context 'when CustomersDot returns an unexpected response' do
          let(:error) { Gitlab::SubscriptionPortal::ProductTrialResponse::Error.new('bad body') }

          before do
            allow(Gitlab::SubscriptionPortal::Client).to receive(:product_trial).and_raise(error)
          end

          it 'tracks the error and returns unavailable', :aggregate_failures do
            expect(Gitlab::ErrorTracking).to receive(:track_exception)
              .with(error, organization_id: organization.id)

            expect(status).to be_error
            expect(status.reason).to eq(:unavailable)
          end
        end
      end

      context 'when the organization has no billing anchor' do
        it 'returns the anchor error without calling CustomersDot', :aggregate_failures do
          expect(status).to be_error
          expect(status.reason).to eq(:no_billing_anchor)
          expect(Gitlab::SubscriptionPortal::Client).not_to have_received(:product_trial)
        end
      end

      context 'when the organization has several top-level groups' do
        before do
          create_list(:group, 2, organization: organization)
        end

        it 'returns the anchor error without calling CustomersDot', :aggregate_failures do
          expect(status).to be_error
          expect(status.reason).to eq(:multiple_billing_anchors)
          expect(Gitlab::SubscriptionPortal::Client).not_to have_received(:product_trial)
        end
      end
    end

    context 'on GitLab Self-Managed' do
      before do
        create_current_license(cloud_licensing_enabled: true)
        stub_application_setting(uuid: 'instance-uuid')
      end

      context 'with any number of top-level groups' do
        where(:group_count) { [0, 1, 2] }

        with_them do
          before do
            create_list(:group, group_count, organization: organization)
          end

          it 'reads the trial of the instance', :aggregate_failures do
            expect(status).to be_success
            expect(Gitlab::SubscriptionPortal::Client).to have_received(:product_trial).with(
              trial_type: :artifact_registry, timeout: described_class::STATUS_HTTP_TIMEOUT_SECONDS,
              instance_id: 'instance-uuid'
            )
          end
        end
      end

      context 'when the instance has no license' do
        before do
          License.current.destroy!
        end

        it 'returns unavailable without calling CustomersDot', :aggregate_failures do
          expect(status).to be_error
          expect(status.reason).to eq(:unavailable)
          expect(Gitlab::SubscriptionPortal::Client).not_to have_received(:product_trial)
        end
      end

      context 'when the instance has an offline license' do
        before do
          create_current_license(cloud_licensing_enabled: true, offline_cloud_licensing_enabled: true)
        end

        it 'returns unavailable without calling CustomersDot', :aggregate_failures do
          expect(status).to be_error
          expect(status.reason).to eq(:unavailable)
          expect(Gitlab::SubscriptionPortal::Client).not_to have_received(:product_trial)
        end
      end

      context 'when the instance has no UUID' do
        before do
          stub_application_setting(uuid: nil)
        end

        it 'returns unavailable without calling CustomersDot', :aggregate_failures do
          expect(status).to be_error
          expect(status.reason).to eq(:unavailable)
          expect(Gitlab::SubscriptionPortal::Client).not_to have_received(:product_trial)
        end
      end
    end
  end

  describe '#start', :saas, :request_store, :use_clean_rails_memory_store_caching do
    let_it_be(:group) { create(:group, organization: organization) }

    let(:eligible_payload) do
      {
        'success' => true,
        'trial_info' => {
          'artifact_registry' => {
            'current_balance' => '0.0', 'trials' => [], 'opt_in_paid' => false,
            'eligible_to_start_new_trial' => true,
            'default_trial_offer' => { 'duration_days' => 30, 'initial_credit_amount' => 100 }
          }
        }
      }
    end

    let(:get_response) do
      instance_double(HTTParty::Response, code: 200, parsed_response: eligible_payload, headers: nil)
    end

    before do
      allow(Gitlab::SubscriptionPortal::Client).to receive(:product_trial).and_call_original
      allow(Gitlab::HTTP).to receive_messages(post: instance_double(HTTParty::Response, code: 201), get: get_response)
    end

    context 'when CustomersDot creates the trial but does not report it as active yet' do
      it 'leaves no cached read, so the next status read reaches CustomersDot', :aggregate_failures do
        trial = described_class.new(organization)

        expect(trial.start.payload[:status]).not_to be_trial_active
        ::Gitlab::SafeRequestStore.clear!
        described_class.new(organization).status

        expect(Gitlab::HTTP).to have_received(:get).twice
      end
    end

    context 'when CustomersDot refuses the trial' do
      before do
        allow(Gitlab::HTTP).to receive(:post).and_return(
          instance_double(HTTParty::Response, code: 422, parsed_response: { 'errors' => ['plan_not_eligible'] })
        )
      end

      it 'returns the refusal without reading the trial', :aggregate_failures do
        result = described_class.new(organization).start

        expect(result.payload[:started].refusal_reason).to eq('plan_not_eligible')
        expect(result.payload[:status]).to be_nil
        expect(Gitlab::HTTP).not_to have_received(:get)
      end
    end

    context 'when the start call fails' do
      before do
        allow(Gitlab::HTTP).to receive(:post).and_raise(Errno::ECONNREFUSED)
      end

      it 'tracks the error and returns unavailable' do
        expect(Gitlab::ErrorTracking).to receive(:track_exception)
          .with(an_instance_of(Gitlab::SubscriptionPortal::StartProductTrialResponse::Error),
            organization_id: organization.id)

        expect(described_class.new(organization).start.reason).to eq(:unavailable)
      end
    end
  end
end
