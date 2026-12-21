# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSubscriptions::RefreshSeatsWorker, :saas, feature_category: :seat_cost_management do
  let(:db_is_read_only) { false }
  let(:worker) { described_class.new }

  describe '#perform_work' do
    subject(:perform_work) { worker.perform_work }

    before do
      allow(Gitlab::Database).to receive(:read_only?).and_return(db_is_read_only)
      stub_saas_features(gitlab_com_subscriptions: true)
    end

    shared_examples 'updates nothing' do
      it 'does not update seat columns' do
        expect do
          perform_work
          gitlab_subscription.reload
        end.to not_change { gitlab_subscription.max_seats_used }
          .and not_change { gitlab_subscription.seats_in_use }
          .and not_change { gitlab_subscription.seats_owed }
          .and not_change { gitlab_subscription.max_seats_used_changed_at }
          .and not_change { gitlab_subscription.last_seat_refresh_at }
      end
    end

    context 'with GitlabSubscriptions requiring refresh', :freeze_time do
      let_it_be_with_refind(:gitlab_subscription) do
        create(:gitlab_subscription,
          namespace: create(:namespace, :with_namespace_settings),
          seats: 2,
          last_seat_refresh_at: 25.hours.ago
        )
      end

      context 'when the DB is not read-only' do
        let_it_be(:premium_plan) { ::GitlabSubscriptions::SystemDefined::Plan.find_by(name: 'premium') }

        let(:subscription_attrs) { nil }

        before do
          gitlab_subscription.update!(subscription_attrs) if subscription_attrs
        end

        context 'with a paid plan' do
          let(:subscription_attrs) { { hosted_plan: premium_plan } }

          before do
            stub_feature_flags(shadow_seats_calculator_in_refresh_seats_worker: false)

            allow_next_found_instance_of(GitlabSubscription) do |subscription|
              allow(subscription).to receive(:refresh_seat_attributes) do
                subscription.max_seats_used = subscription.seats + 3
                subscription.seats_in_use = subscription.seats + 2
                subscription.seats_owed = subscription.seats + 1
              end
            end
          end

          include_examples 'an idempotent worker' do
            it 'updates seat count columns' do
              expect do
                perform_work
                gitlab_subscription.reload
              end.to change { gitlab_subscription.max_seats_used }.from(0).to(5)
                .and change { gitlab_subscription.seats_in_use }.from(0).to(4)
                .and change { gitlab_subscription.seats_owed }.from(0).to(3)
                .and change { gitlab_subscription.max_seats_used_changed_at }.from(nil).to(be_like_time(Time.current))
                .and change { gitlab_subscription.last_seat_refresh_at }.to(be_like_time(Time.current))
            end

            it 'updates last_seat_refresh_at without callbacks' do
              expect_next_found_instance_of(GitlabSubscription) do |subscription|
                expect(subscription).to receive(:update_column).with(:last_seat_refresh_at, Time.current)
              end

              perform_work
            end
          end
        end

        context 'when shadowing the seats calculator', :click_house do
          let_it_be(:group) { create(:group) }
          let_it_be(:owner) { create(:user) }

          let(:subscription_attrs) { { namespace: group, hosted_plan: premium_plan } }

          before_all do
            group.add_owner(owner)
          end

          before do
            insert_users_to_click_house([owner])
            insert_members_to_click_house(group.members)
          end

          context 'when shadow_seats_calculator_in_refresh_seats_worker is disabled' do
            before do
              stub_feature_flags(shadow_seats_calculator_in_refresh_seats_worker: false)
            end

            it 'does not log a parity check result' do
              perform_work

              expect(worker.logging_extras).not_to have_key(
                'extra.gitlab_subscriptions_refresh_seats_worker.production_billable_total'
              )
            end
          end

          it 'logs the parity check result' do
            perform_work

            expect(worker.logging_extras).to include(
              'extra.gitlab_subscriptions_refresh_seats_worker.gl_root_namespace_id' => group.id,
              'extra.gitlab_subscriptions_refresh_seats_worker.production_billable_total' => 1,
              'extra.gitlab_subscriptions_refresh_seats_worker.click_house_billable_total' => 1,
              'extra.gitlab_subscriptions_refresh_seats_worker.billable_total_difference' => 0
            )
          end
        end

        context 'with a free plan' do
          let(:subscription_attrs) { { hosted_plan: nil } }

          include_examples 'updates nothing'
        end

        context 'with a trial plan' do
          let(:subscription_attrs) do
            {
              hosted_plan: premium_plan,
              trial: true,
              trial_starts_on: Date.current,
              trial_ends_on: 1.month.from_now
            }
          end

          include_examples 'updates nothing'
        end
      end

      context 'when the database is read_only' do
        let(:db_is_read_only) { true }

        include_examples 'updates nothing'
      end
    end

    context 'with no GitlabSubscriptions requiring refresh' do
      let_it_be(:gitlab_subscription) do
        create(
          :gitlab_subscription,
          namespace: create(:namespace, :with_namespace_settings),
          seats: 11,
          max_seats_used: 11,
          last_seat_refresh_at: 1.hour.ago.to_fs(:db)
        )
      end

      include_examples 'updates nothing'
    end
  end

  describe '#max_running_jobs' do
    subject { worker.max_running_jobs }

    it { is_expected.to eq(described_class::MAX_RUNNING_JOBS) }
  end

  describe '#remaining_work_count', :freeze_time do
    let_it_be_with_reload(:subscriptions_requiring_refresh) do
      create_list(:gitlab_subscription, 8, last_seat_refresh_at: 3.days.ago)
    end

    subject(:remaining_work_count) { worker.remaining_work_count }

    context 'when there is remaining work' do
      it { is_expected.to eq(described_class::MAX_RUNNING_JOBS + 1) }
    end

    context 'when there is no remaining work' do
      before do
        subscriptions_requiring_refresh.map { |sub| sub.update!(last_seat_refresh_at: Time.current) }
      end

      it { is_expected.to eq(0) }
    end
  end
end
