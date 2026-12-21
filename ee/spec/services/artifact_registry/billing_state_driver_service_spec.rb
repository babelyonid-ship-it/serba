# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ArtifactRegistry::BillingStateDriverService, :aggregate_failures, :freeze_time, feature_category: :artifact_registry do
  using RSpec::Parameterized::TableSyntax

  let_it_be(:organization) { create(:organization) }
  let_it_be_with_reload(:mapping) { create(:artifact_registry_namespace_mapping, organization: organization) }

  let(:client) { instance_double(ArtifactRegistry::Client) }
  let(:resolver) { instance_double(ArtifactRegistry::UsageLimitResolver) }
  let(:logger) { instance_double(ArtifactRegistry::Logger, info: nil, warn: nil, error: nil) }
  let(:run_counter) { instance_double(Prometheus::Client::Counter, increment: nil) }
  let(:unknown_counter) { instance_double(Prometheus::Client::Counter, increment: nil) }
  let(:resolve_verdict) { verdict(:allowed, status: 200) }
  let(:client_options) { [] }
  let(:calls) { [] }

  before do
    allow(ArtifactRegistry::Client).to receive(:new) do |**options|
      client_options << options
      client
    end

    %i[suspend unsuspend limit_block unlimit_block].each do |action|
      allow(client).to receive(action) do |uuid:|
        calls << [action, uuid]
        ArtifactRegistry::Namespace.new('id' => uuid, 'status' => 'active')
      end
    end

    allow(ArtifactRegistry::UsageLimitResolver).to receive(:new).and_return(resolver)
    allow(resolver).to receive(:resolve) do |root_namespace_id:|
      calls << [:resolve, root_namespace_id]
      resolve_verdict
    end

    allow(ArtifactRegistry::Logger).to receive(:build).and_return(logger)

    allow(Gitlab::Metrics).to receive(:counter).and_call_original
    allow(Gitlab::Metrics).to receive(:counter)
      .with(:artifact_registry_billing_driver_resolve_unknown_total, any_args).and_return(unknown_counter)
    allow(Gitlab::Metrics).to receive(:counter)
      .with(:artifact_registry_billing_driver_runs_total, any_args).and_return(run_counter)
  end

  # @note Each mail is its argument list. The matcher allows no other mail of the kind, so with no mail it
  #   expects none.
  def enqueue_lapse_mails(*mails)
    enqueue_notice_mails(:artifact_registry_plan_lapsed_email, mails)
  end

  def enqueue_suspension_mails(*mails)
    enqueue_notice_mails(:artifact_registry_suspended_email, mails)
  end

  def enqueue_notice_mails(method, mails)
    mails.tally.reduce(have_enqueued_mail(Notify, method).exactly(mails.size).times) do |matcher, (args, count)|
      matcher.and(have_enqueued_mail(Notify, method).with(*args).exactly(count).times)
    end
  end

  def verdict(kind, status: nil, block_reason: nil, alerting: false)
    instance_double(ArtifactRegistry::UsageLimitResolver::Verdict,
      allowed?: kind == :allowed, blocked?: kind == :blocked, unknown?: kind == :unknown,
      alerting?: alerting, status: status, block_reason: block_reason)
  end

  def execute(mode = :run, **options)
    described_class.new(mode: mode, **options).execute
  end

  # @note Each example already runs in the travel_to block of :freeze_time, and travel_to refuses a nested block.
  def at_time(time)
    frozen_at = Time.current
    travel_to(time)
    yield
  ensure
    travel_to(frozen_at)
  end

  def condition_calls(action)
    calls.select { |call| call.first == action }.map(&:last)
  end

  def suspension_calls
    actions = %i[suspend unsuspend]
    calls.select { |call| actions.include?(call.first) }
  end

  def limit_calls
    actions = %i[limit_block unlimit_block]
    calls.select { |call| actions.include?(call.first) }
  end

  def stub_read(target, status:, billing_entity_id:, billing_entity_type: 'top_level_group')
    attributes = { 'id' => target.ar_namespace_id, 'slug' => 'acme', 'status' => status }
    attributes['billing_entity_type'] = billing_entity_type if billing_entity_type
    attributes['billing_entity_id'] = billing_entity_id.to_s if billing_entity_id

    allow(client).to receive(:namespace).with(uuid: target.ar_namespace_id)
      .and_return(ArtifactRegistry::Namespace.new(attributes))
  end

  def renewal_mappings
    ArtifactRegistry::NamespaceMapping.for_organization_id(organization.id)
  end

  describe 'the mode' do
    it 'refuses a mode it does not know' do
      expect { described_class.new(mode: :unknown) }.to raise_error(ArgumentError, 'unknown mode: :unknown')
    end

    # @note The constructor refuses an unknown mode, so the dispatch reaches its unmatched branch
    #   only through the mode it reads.
    it 'runs nothing for a mode it does not know' do
      service = described_class.new(mode: :run)
      service.instance_variable_set(:@mode, :unknown)

      service.execute

      expect(calls).to be_empty
    end
  end

  context 'on GitLab.com', :saas_gitlab_com_subscriptions do
    let_it_be(:premium_plan) { create(:premium_plan) }
    let_it_be(:free_plan) { create(:free_plan) }
    let_it_be(:bronze_plan) { create(:bronze_plan) }
    let_it_be(:premium_trial_plan) { create(:premium_trial_plan) }
    let_it_be(:ultimate_trial_plan) { create(:ultimate_trial_plan) }

    let(:current_payer) { create(:group_with_plan, plan: :premium_plan, organization: organization) }
    let(:lapsed_payer) { lapse(changed_at: 30.days.ago) }
    let(:renewed_payer) { renew(lapse(changed_at: 30.days.ago)) }
    let(:unreadable_payer) { create(:group, organization: organization) }

    def lapse(changed_at:, term_ends_on: 6.months.from_now.to_date, group: nil, plan: free_plan)
      group ||= create(:group, organization: organization)
      subscription = at_time(changed_at - 2.months) do
        create(:gitlab_subscription, :premium, namespace: group, start_date: Date.current, end_date: term_ends_on)
      end

      at_time(changed_at) { subscription.update!(hosted_plan: plan) }

      group
    end

    def renew(group)
      group.gitlab_subscription.update!(hosted_plan: premium_plan)

      group
    end

    # @note The lapse notice went out on the lapse date, so the suspension date is 14 days after it.
    def make_due(target = mapping)
      target.update!(lapse_notice_sent_at: 30.days.ago, suspension_date: 16.days.ago.to_date)
    end

    def owned_by(group, *owners)
      owners.each { |owner| group.add_owner(owner) }

      group
    end

    describe 'the suspension arm of a run' do
      context 'when the namespace is due for suspension' do
        before do
          make_due
        end

        it 'suspends an active namespace by its UUID' do
          stub_read(mapping, status: 'active', billing_entity_id: lapsed_payer.id)

          execute

          expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
        end

        it 'makes no second suspend call for a suspended namespace' do
          stub_read(mapping, status: 'suspended', billing_entity_id: lapsed_payer.id)

          execute

          expect(suspension_calls).to be_empty
        end

        context 'when another status masks the suspension' do
          where(:status) { %w[limit_blocked disabled blocked deleted purged] }

          with_them do
            it 'suspends anyway' do
              stub_read(mapping, status: status, billing_entity_id: lapsed_payer.id)

              execute

              expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
            end
          end
        end

        it 'still suspends a namespace whose status it does not recognize, and counts the value',
          :aggregate_failures do
          stub_read(mapping, status: 'quarantined', billing_entity_id: lapsed_payer.id)

          response = execute

          expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
          expect(condition_calls(:unsuspend)).to be_empty
          expect(response.payload[:counts]).to include(unrecognized_status: 1)
        end
      end

      context 'when the namespace is not due for suspension' do
        it 'unsuspends a suspended namespace by its UUID' do
          stub_read(mapping, status: 'suspended', billing_entity_id: current_payer.id)

          execute

          expect(condition_calls(:unsuspend)).to eq([mapping.ar_namespace_id])
        end

        it 'leaves an active namespace alone' do
          stub_read(mapping, status: 'active', billing_entity_id: current_payer.id)

          execute

          expect(suspension_calls).to be_empty
        end

        it 'makes no suspension call for a limit-blocked namespace' do
          stub_read(mapping, status: 'limit_blocked', billing_entity_id: current_payer.id)

          execute

          expect(suspension_calls).to be_empty
        end

        context 'when a higher-precedence status masks the suspension' do
          where(:status) { %w[disabled blocked deleted purged] }

          with_them do
            it 'unsuspends anyway' do
              stub_read(mapping, status: status, billing_entity_id: current_payer.id)

              execute

              expect(condition_calls(:unsuspend)).to eq([mapping.ar_namespace_id])
            end
          end
        end

        it 'never unsuspends a namespace whose status it does not recognize, and counts the value',
          :aggregate_failures do
          stub_read(mapping, status: 'quarantined', billing_entity_id: current_payer.id)

          response = execute

          expect(suspension_calls).to be_empty
          expect(response.payload[:counts]).to include(unrecognized_status: 1)
        end

        it 'unsuspends a renewed namespace and clears the recorded suspension date', :aggregate_failures do
          make_due
          stub_read(mapping, status: 'suspended', billing_entity_id: renewed_payer.id)

          execute

          expect(condition_calls(:unsuspend)).to eq([mapping.ar_namespace_id])
          expect(mapping.reload.suspension_date).to be_nil
        end
      end

      context 'when the payer is on ultimate_trial_paid_customer' do
        it 'is not due for suspension' do
          payer = create(:group_with_plan, plan: :ultimate_trial_paid_customer_plan, organization: organization)
          stub_read(mapping, status: 'active', billing_entity_id: payer.id)

          execute

          expect(suspension_calls).to be_empty
        end

        it 'is not due for suspension once the trial ends and the payer is back on Premium', :aggregate_failures do
          payer = create(:group_with_plan, plan: :ultimate_trial_paid_customer_plan, organization: organization)
          at_time(1.day.ago) { payer.gitlab_subscription.update!(hosted_plan: premium_plan) }
          stub_read(mapping, status: 'active', billing_entity_id: payer.id)

          execute

          expect(suspension_calls).to be_empty
          expect(mapping.reload.suspension_date).to be_nil
        end
      end

      context 'when the payer moved from a registry plan to the ultimate trial plan' do
        it 'suspends the namespace, because the trial plan is not a registry plan', :aggregate_failures do
          changed_at = 30.days.ago
          payer = lapse(changed_at: changed_at, plan: ultimate_trial_plan)
          stub_read(mapping, status: 'active', billing_entity_id: payer.id)

          at_time(changed_at) { execute }
          execute

          expect(mapping.reload.suspension_date).to eq((30.days.ago + 14.days).to_date)
          expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
        end
      end

      context 'when the payer moved from a registry plan to the premium trial plan' do
        it 'suspends the namespace, because the trial plan is not a registry plan', :aggregate_failures do
          changed_at = 30.days.ago
          payer = lapse(changed_at: changed_at, plan: premium_trial_plan)
          stub_read(mapping, status: 'active', billing_entity_id: payer.id)

          at_time(changed_at) { execute }
          execute

          expect(mapping.reload.suspension_date).to eq((30.days.ago + 14.days).to_date)
          expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
        end
      end

      context 'when the payer is on a registry plan that has ended' do
        it 'treats the term end as a lapse and keeps full access for 14 days after the lapse notice',
          :aggregate_failures do
          payer = current_payer
          payer.gitlab_subscription.update!(end_date: 10.days.ago.to_date)
          stub_read(mapping, status: 'active', billing_entity_id: payer.id)

          execute

          expect(mapping.reload.suspension_date).to eq(14.days.from_now.to_date)
          expect(mapping.lapse_notice_sent_at).to eq(Time.current)
          expect(suspension_calls).to be_empty
        end
      end

      describe 'reading the lapse date from the subscription history' do
        it 'records the suspension date 14 days after a plan change that came before the term end, ' \
          'when the lapse notice went out on the day of the change', :aggregate_failures do
          changed_at = 3.days.ago
          payer = lapse(changed_at: changed_at, term_ends_on: 5.months.from_now.to_date)
          stub_read(mapping, status: 'active', billing_entity_id: payer.id)

          at_time(changed_at) { execute }

          expect(mapping.reload.suspension_date).to eq((3.days.ago + 14.days).to_date)
          expect(suspension_calls).to be_empty
        end

        it 'reads the lapse date from the history of a group that moved to Bronze and suspends it after ' \
          'the grace period', :aggregate_failures do
          changed_at = 3.days.ago
          payer = lapse(changed_at: changed_at, term_ends_on: 5.months.from_now.to_date, plan: bronze_plan)
          stub_read(mapping, status: 'active', billing_entity_id: payer.id)

          at_time(changed_at) { execute }

          expect(mapping.reload.suspension_date).to eq((3.days.ago + 14.days).to_date)
          expect(suspension_calls).to be_empty

          at_time(14.days.from_now) { execute }

          expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
        end

        it 'records the suspension date 14 days after the lapse notice when the term end and the plan change ' \
          'both came before it', :aggregate_failures do
          payer = lapse(changed_at: 3.days.ago, term_ends_on: 10.days.ago.to_date)
          stub_read(mapping, status: 'active', billing_entity_id: payer.id)

          execute

          expect(mapping.reload.suspension_date).to eq(14.days.from_now.to_date)
          expect(suspension_calls).to be_empty
        end

        it 'keeps full access for 14 days after the lapse and suspends once the suspension date is reached',
          :aggregate_failures do
          payer = lapse(changed_at: Time.current, term_ends_on: 5.months.from_now.to_date)
          stub_read(mapping, status: 'active', billing_entity_id: payer.id)

          execute
          at_time(13.days.from_now) { execute }

          expect(suspension_calls).to be_empty

          at_time(14.days.from_now) { execute }

          expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
        end

        it 'keeps a suspension date already recorded for the lapse' do
          recorded = 20.days.from_now.to_date
          mapping.update!(lapse_notice_sent_at: 3.days.ago, suspension_date: recorded)
          stub_read(mapping, status: 'active', billing_entity_id: lapse(changed_at: 3.days.ago).id)

          execute

          expect(mapping.reload.suspension_date).to eq(recorded)
        end
      end

      context 'when the plan cannot be read' do
        it 'makes no suspension call, so it never lifts a suspension, and counts the namespace',
          :aggregate_failures do
          stub_read(mapping, status: 'suspended', billing_entity_id: unreadable_payer.id)

          response = execute

          expect(suspension_calls).to be_empty
          expect(mapping.reload.suspension_date).to be_nil
          expect(response.payload[:counts]).to include(unreadable_plan: 1)
        end

        it 'counts a root group on a free plan that has no history row', :aggregate_failures do
          payer = create(:group_with_plan, plan: :free_plan, organization: organization)
          expect(payer.gitlab_subscription_histories).to be_empty
          stub_read(mapping, status: 'suspended', billing_entity_id: payer.id)

          response = execute

          expect(suspension_calls).to be_empty
          expect(mapping.reload.suspension_date).to be_nil
          expect(response.payload[:counts]).to include(unreadable_plan: 1)
        end

        it 'still reconciles the limit block' do
          stub_read(mapping, status: 'active', billing_entity_id: unreadable_payer.id)
          allow(resolver).to receive(:resolve)
            .and_return(verdict(:blocked, status: 402, block_reason: 'usage_not_allowed'))

          execute

          expect(condition_calls(:limit_block)).to eq([mapping.ar_namespace_id])
        end
      end
    end

    describe 'the plan-lapse notices' do
      let_it_be(:owner) { create(:user) }
      let_it_be(:second_owner) { create(:user) }

      let(:enqueue_failures) { {} }

      # @note enqueue_failures maps a recipient's user ID to the error the enqueue raises, or to false for a job
      #   the queue refuses. Every other recipient's mail is queued.
      def stub_enqueue_failures
        %i[artifact_registry_plan_lapsed_email artifact_registry_suspended_email].each do |method|
          allow(Notify).to receive(method).and_wrap_original do |original, organization_id, user_id, *rest|
            next original.call(organization_id, user_id, *rest) unless enqueue_failures.key?(user_id)

            failure = enqueue_failures[user_id]
            delivery = instance_double(ActionMailer::MessageDelivery)
            allow(delivery).to receive(:deliver_later) do
              raise failure if failure

              false
            end
            delivery
          end
        end
      end

      def failed_notice_log(notice, recipient, error_message)
        hash_including(Labkit::Fields::GL_ORGANIZATION_ID => organization.id,
          ar_namespace_id: mapping.ar_namespace_id, notice: notice, recipient_user_id: recipient.id,
          Labkit::Fields::ERROR_MESSAGE => error_message)
      end

      context 'when a run first finds the plan lapsed' do
        it 'queues the lapse notice to the owner of the billed group, records it with the suspension date ' \
          '14 days later, and makes no suspend call', :aggregate_failures do
          payer = owned_by(lapse(changed_at: Time.current), owner)
          stub_read(mapping, status: 'active', billing_entity_id: payer.id)

          expect { execute }
            .to enqueue_lapse_mails([organization.id, owner.id, 14.days.from_now.to_date, payer.id])
          expect(mapping.reload.lapse_notice_sent_at).to eq(Time.current)
          expect(mapping.suspension_date).to eq(14.days.from_now.to_date)
          expect(suspension_calls).to be_empty
        end

        it 'sends the lapse notice to a namespace already past day 14 and suspends it 14 days after the ' \
          'notice, not in the same run', :aggregate_failures do
          payer = owned_by(lapse(changed_at: 30.days.ago), owner)
          stub_read(mapping, status: 'active', billing_entity_id: payer.id)

          expect { execute }.to enqueue_lapse_mails([organization.id, owner.id, anything, payer.id])
          expect(mapping.reload.suspension_date).to eq(14.days.from_now.to_date)
          expect(suspension_calls).to be_empty

          at_time(13.days.from_now) { execute }

          expect(suspension_calls).to be_empty

          at_time(14.days.from_now) { execute }

          expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
        end

        it 'sends the lapse notice to a namespace whose suspension date was recorded before notices existed, ' \
          'and moves its suspension to 14 days after the notice', :aggregate_failures do
          mapping.update!(suspension_date: 16.days.ago.to_date)
          payer = owned_by(lapse(changed_at: 30.days.ago), owner)
          stub_read(mapping, status: 'active', billing_entity_id: payer.id)

          expect { execute }.to enqueue_lapse_mails([organization.id, owner.id, anything, payer.id])
          expect(mapping.reload.lapse_notice_sent_at).to eq(Time.current)
          expect(mapping.suspension_date).to eq(14.days.from_now.to_date)
          expect(suspension_calls).to be_empty
        end

        it 'lifts a suspension the earlier driver set on such a namespace until 14 days after the notice, ' \
          'then suspends it again', :aggregate_failures do
          mapping.update!(suspension_date: 16.days.ago.to_date)
          payer = owned_by(lapse(changed_at: 30.days.ago), owner)
          stub_read(mapping, status: 'suspended', billing_entity_id: payer.id)

          expect { execute }
            .to enqueue_lapse_mails([organization.id, owner.id, anything, payer.id]).and enqueue_suspension_mails
          expect(mapping.reload.suspension_date).to eq(14.days.from_now.to_date)
          expect(suspension_calls).to eq([[:unsuspend, mapping.ar_namespace_id]])

          stub_read(mapping, status: 'active', billing_entity_id: payer.id)

          expect { at_time(14.days.from_now) { execute } }
            .to enqueue_suspension_mails([organization.id, owner.id, payer.id])
          expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
        end

        it 'does not send the lapse notice again on a later run', :aggregate_failures do
          payer = owned_by(lapse(changed_at: 30.days.ago), owner)
          stub_read(mapping, status: 'active', billing_entity_id: payer.id)

          expect { execute }.to enqueue_lapse_mails([organization.id, owner.id, anything, payer.id])
          expect { at_time(1.day.from_now) { execute } }.not_to have_enqueued_mail
          expect(mapping.reload.lapse_notice_sent_at).to eq(Time.current)
          expect(mapping.suspension_date).to eq(14.days.from_now.to_date)
        end
      end

      describe 'the recipients' do
        it 'queues one notice per owner of the top-level group, and none to a blocked or deactivated owner, ' \
          'a maintainer or a subgroup owner', :aggregate_failures do
          blocked_owner, deactivated_owner, maintainer, subgroup_owner = create_list(:user, 4)
          payer = owned_by(lapse(changed_at: 30.days.ago), owner, second_owner, blocked_owner, deactivated_owner)
          payer.add_maintainer(maintainer)
          create(:group, parent: payer).add_owner(subgroup_owner)
          blocked_owner.block!
          deactivated_owner.deactivate!
          stub_read(mapping, status: 'active', billing_entity_id: payer.id)

          expect { execute }.to enqueue_lapse_mails([organization.id, owner.id, anything, payer.id],
            [organization.id, second_owner.id, anything, payer.id])
        end

        it 'queues no notice to a project bot or a service account that owns the top-level group',
          :aggregate_failures do
          project_bot = create(:user, :project_bot)
          service_account = create(:user, :service_account)
          payer = owned_by(lapse(changed_at: 30.days.ago), owner, project_bot, service_account)
          stub_read(mapping, status: 'active', billing_entity_id: payer.id)

          expect { execute }.to enqueue_lapse_mails([organization.id, owner.id, anything, payer.id])
          expect(mapping.reload.lapse_notice_sent_at).to eq(Time.current)
        end

        it 'records the notice as sent with no email when every owner is blocked or deactivated, and counts ' \
          'the namespace', :aggregate_failures do
          blocked_owner, deactivated_owner = create_list(:user, 2)
          payer = owned_by(lapse(changed_at: 30.days.ago), blocked_owner, deactivated_owner)
          blocked_owner.block!
          deactivated_owner.deactivate!
          stub_read(mapping, status: 'active', billing_entity_id: payer.id)

          response = nil
          expect { response = execute }.not_to have_enqueued_mail
          expect(mapping.reload.lapse_notice_sent_at).to eq(Time.current)
          expect(mapping.suspension_date).to eq(14.days.from_now.to_date)
          expect(response.payload[:counts]).to include(notice_without_recipients: 1)
        end
      end

      describe 'a notice email that fails to queue' do
        before do
          stub_enqueue_failures
        end

        where(:case_name, :error_class, :error_message) do
          'the enqueue raises'            | RedisClient::CannotConnectError | 'queue unavailable'
          'the connection pool times out' | ConnectionPool::TimeoutError    | 'Waited 1 sec'
          'the enqueue returns false'     | nil                             | 'the queue refused the mail delivery job'
        end

        with_them do
          let(:enqueue_failure) { error_class&.new(error_message) || false }

          it 'records the notice when it queues for one owner and fails for another, logs and counts the ' \
            'failed owner, and does not repeat the notice', :aggregate_failures do
            payer = owned_by(lapse(changed_at: 30.days.ago), owner, second_owner)
            enqueue_failures[second_owner.id] = enqueue_failure
            stub_read(mapping, status: 'active', billing_entity_id: payer.id)

            response = nil
            expect { response = execute }.to enqueue_lapse_mails([organization.id, owner.id, anything, payer.id])
            expect(mapping.reload.lapse_notice_sent_at).to eq(Time.current)
            expect(mapping.suspension_date).to eq(14.days.from_now.to_date)
            expect(response.payload[:counts]).to include(failed_notice_email: 1)
            expect(logger).to have_received(:warn).with(failed_notice_log(:lapse, second_owner, error_message))

            enqueue_failures.clear

            expect { at_time(1.day.from_now) { execute } }.not_to have_enqueued_mail
          end

          it 'leaves the record empty when the notice fails for every owner, and sends it on the next run',
            :aggregate_failures do
            payer = owned_by(lapse(changed_at: 30.days.ago), owner, second_owner)
            enqueue_failures.merge!(owner.id => enqueue_failure, second_owner.id => enqueue_failure)
            stub_read(mapping, status: 'active', billing_entity_id: payer.id)

            response = nil
            expect { response = execute }.not_to have_enqueued_mail
            expect(mapping.reload.lapse_notice_sent_at).to be_nil
            expect(mapping.suspension_date).to be_nil
            expect(suspension_calls).to be_empty
            expect(response.payload[:counts]).to include(failed_notice_email: 2)

            [owner, second_owner].each do |recipient|
              expect(logger).to have_received(:warn).with(failed_notice_log(:lapse, recipient, error_message)).once
            end

            enqueue_failures.clear

            expect { at_time(1.day.from_now) { execute } }.to enqueue_lapse_mails(
              [organization.id, owner.id, anything, payer.id], [organization.id, second_owner.id, anything, payer.id]
            )
            expect(mapping.reload.lapse_notice_sent_at).to eq(1.day.from_now)
            expect(mapping.suspension_date).to eq(15.days.from_now.to_date)
          end
        end
      end

      describe 'the error tracking of a notice email that fails to queue' do
        before do
          stub_enqueue_failures
          allow(Gitlab::ErrorTracking).to receive(:track_exception)
        end

        where(:case_name, :error_class) do
          'the enqueue raises'            | RedisClient::CannotConnectError
          'the connection pool times out' | ConnectionPool::TimeoutError
        end

        with_them do
          it 'tracks the exception with the organization, the failed owner and the lapse notice' do
            payer = owned_by(lapse(changed_at: 30.days.ago), owner, second_owner)
            enqueue_failures[second_owner.id] = error_class.new('queue unavailable')
            stub_read(mapping, status: 'active', billing_entity_id: payer.id)

            execute

            expect(Gitlab::ErrorTracking).to have_received(:track_exception).with(
              an_instance_of(error_class),
              hash_including(Labkit::Fields::GL_ORGANIZATION_ID => organization.id,
                ar_namespace_id: mapping.ar_namespace_id, recipient_user_id: second_owner.id, notice: :lapse)
            ).once
          end
        end

        it 'tracks the exception with the suspension notice when the suspension notice fails to queue' do
          make_due
          payer = owned_by(lapsed_payer, owner, second_owner)
          enqueue_failures[second_owner.id] = RedisClient::CannotConnectError.new('queue unavailable')
          stub_read(mapping, status: 'active', billing_entity_id: payer.id)

          execute

          expect(Gitlab::ErrorTracking).to have_received(:track_exception).with(
            an_instance_of(RedisClient::CannotConnectError),
            hash_including(Labkit::Fields::GL_ORGANIZATION_ID => organization.id,
              ar_namespace_id: mapping.ar_namespace_id, recipient_user_id: second_owner.id, notice: :suspension)
          ).once
        end

        it 'tracks no exception when the queue refuses the mail delivery job' do
          payer = owned_by(lapse(changed_at: 30.days.ago), owner, second_owner)
          enqueue_failures[second_owner.id] = false
          stub_read(mapping, status: 'active', billing_entity_id: payer.id)

          execute

          expect(Gitlab::ErrorTracking).not_to have_received(:track_exception)
        end
      end

      it 'sends and records no notice for a plan it cannot read, while it notifies a namespace whose plan ' \
        'lapsed', :aggregate_failures do
        lapsed_mapping = create(:artifact_registry_namespace_mapping, organization: create(:organization))
        stub_read(mapping, status: 'active', billing_entity_id: owned_by(unreadable_payer, owner).id)
        stub_read(lapsed_mapping, status: 'active',
          billing_entity_id: owned_by(lapse(changed_at: 30.days.ago), second_owner).id)

        expect { execute }
          .to enqueue_lapse_mails([lapsed_mapping.organization_id, second_owner.id, anything, anything])
        expect(mapping.reload.lapse_notice_sent_at).to be_nil
        expect(mapping.suspension_date).to be_nil
      end

      context 'when the namespace is deleted or purged' do
        where(:status) { %w[deleted purged] }

        with_them do
          it 'sends no email but writes each notice column when it would have queued that email',
            :aggregate_failures do
            payer = owned_by(lapse(changed_at: 30.days.ago), owner)
            stub_read(mapping, status: status, billing_entity_id: payer.id)

            expect { execute }.not_to have_enqueued_mail
            expect(mapping.reload.lapse_notice_sent_at).to eq(Time.current)
            expect(mapping.suspension_date).to eq(14.days.from_now.to_date)
            expect(mapping.suspension_notice_sent_at).to be_nil

            expect { at_time(14.days.from_now) { execute } }.not_to have_enqueued_mail
            expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
            expect(mapping.reload.suspension_notice_sent_at).to eq(14.days.from_now)
          end
        end
      end

      describe 'the suspension notice' do
        it 'queues the suspension notice to the owner in the run that suspends the namespace, and records it',
          :aggregate_failures do
          make_due
          payer = owned_by(lapsed_payer, owner)
          stub_read(mapping, status: 'active', billing_entity_id: payer.id)

          expect { execute }
            .to enqueue_suspension_mails([organization.id, owner.id, payer.id]).and enqueue_lapse_mails
          expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
          expect(mapping.reload.suspension_notice_sent_at).to eq(Time.current)
        end

        it 'queues the suspension notice to a namespace found suspended with no suspension notice recorded',
          :aggregate_failures do
          make_due
          payer = owned_by(lapsed_payer, owner)
          stub_read(mapping, status: 'suspended', billing_entity_id: payer.id)

          expect { execute }.to enqueue_suspension_mails([organization.id, owner.id, payer.id])
          expect(suspension_calls).to be_empty
          expect(mapping.reload.suspension_notice_sent_at).to eq(Time.current)
        end

        it 'does not send the suspension notice again on a later run', :aggregate_failures do
          make_due
          payer = owned_by(lapsed_payer, owner)
          stub_read(mapping, status: 'active', billing_entity_id: payer.id)

          expect { execute }.to enqueue_suspension_mails([organization.id, owner.id, payer.id])

          stub_read(mapping, status: 'suspended', billing_entity_id: payer.id)

          expect { at_time(1.day.from_now) { execute } }.not_to have_enqueued_mail
          expect(mapping.reload.suspension_notice_sent_at).to eq(Time.current)
        end

        it 'records the suspension notice when it queues for one owner and fails for another, and does not ' \
          'repeat it', :aggregate_failures do
          stub_enqueue_failures
          make_due
          payer = owned_by(lapsed_payer, owner, second_owner)
          enqueue_failures[second_owner.id] = RedisClient::CannotConnectError.new('queue unavailable')
          stub_read(mapping, status: 'active', billing_entity_id: payer.id)

          response = nil
          expect { response = execute }.to enqueue_suspension_mails([organization.id, owner.id, payer.id])
          expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
          expect(mapping.reload.suspension_notice_sent_at).to eq(Time.current)
          expect(response.payload[:counts]).to include(failed_notice_email: 1)
          expect(logger).to have_received(:warn).with(failed_notice_log(:suspension, second_owner, 'queue unavailable'))

          enqueue_failures.clear
          stub_read(mapping, status: 'suspended', billing_entity_id: payer.id)

          expect { at_time(1.day.from_now) { execute } }.not_to have_enqueued_mail
        end

        it 'suspends the namespace but leaves the suspension notice unrecorded when it fails for every owner, ' \
          'and sends it on the next run', :aggregate_failures do
          stub_enqueue_failures
          make_due
          payer = owned_by(lapsed_payer, owner, second_owner)
          failure = RedisClient::CannotConnectError.new('queue unavailable')
          enqueue_failures.merge!(owner.id => failure, second_owner.id => failure)
          stub_read(mapping, status: 'active', billing_entity_id: payer.id)

          response = nil
          expect { response = execute }.not_to have_enqueued_mail
          expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
          expect(mapping.reload.suspension_notice_sent_at).to be_nil
          expect(response.payload[:counts]).to include(failed_notice_email: 2)

          [owner, second_owner].each do |recipient|
            expect(logger).to have_received(:warn)
              .with(failed_notice_log(:suspension, recipient, 'queue unavailable')).once
          end

          enqueue_failures.clear
          stub_read(mapping, status: 'suspended', billing_entity_id: payer.id)

          expect { at_time(1.day.from_now) { execute } }.to enqueue_suspension_mails(
            [organization.id, owner.id, payer.id], [organization.id, second_owner.id, payer.id]
          )
          expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
          expect(mapping.reload.suspension_notice_sent_at).to eq(1.day.from_now)
        end
      end

      it 'clears the notice record when the plan includes the registry again, so a new lapse sends both ' \
        'notices again', :aggregate_failures do
        mapping.update!(lapse_notice_sent_at: 30.days.ago, suspension_date: 16.days.ago.to_date,
          suspension_notice_sent_at: 16.days.ago)
        payer = owned_by(renewed_payer, owner)
        stub_read(mapping, status: 'suspended', billing_entity_id: payer.id)

        expect { execute }.not_to have_enqueued_mail
        expect(condition_calls(:unsuspend)).to eq([mapping.ar_namespace_id])
        expect(mapping.reload).to have_attributes(lapse_notice_sent_at: nil, suspension_date: nil,
          suspension_notice_sent_at: nil)

        payer.gitlab_subscription.update!(hosted_plan: free_plan)
        stub_read(mapping, status: 'active', billing_entity_id: payer.id)

        expect do
          at_time(1.day.from_now) { execute }
          at_time(15.days.from_now) { execute }
        end.to enqueue_lapse_mails([organization.id, owner.id, anything, payer.id])
          .and enqueue_suspension_mails([organization.id, owner.id, payer.id])
      end

      it 'clears the notice record in the renewal trigger and queues no notice', :aggregate_failures do
        mapping.update!(lapse_notice_sent_at: 30.days.ago, suspension_date: 16.days.ago.to_date,
          suspension_notice_sent_at: 16.days.ago)
        stub_read(mapping, status: 'suspended', billing_entity_id: owned_by(renewed_payer, owner).id)

        expect { execute(:renewal, mappings: renewal_mappings) }.not_to have_enqueued_mail
        expect(condition_calls(:unsuspend)).to eq([mapping.ar_namespace_id])
        expect(mapping.reload).to have_attributes(lapse_notice_sent_at: nil, suspension_date: nil,
          suspension_notice_sent_at: nil)
      end

      context 'when the plan renewed while the driver flag was off and then lapsed again' do
        it 'sends the lapse notice again with a new suspension date, and makes no suspend call for the ' \
          'suspension date of the earlier lapse', :aggregate_failures do
          payer = owned_by(lapse(changed_at: 30.days.ago), owner)
          stub_read(mapping, status: 'active', billing_entity_id: payer.id)

          expect { at_time(30.days.ago) { execute } }
            .to enqueue_lapse_mails([organization.id, owner.id, anything, payer.id])

          stub_feature_flags(artifact_registry_billing_state_driver: false)

          expect do
            at_time(25.days.ago) do
              renew(payer)
              execute
            end
          end.not_to have_enqueued_mail

          at_time(5.days.ago) { payer.gitlab_subscription.update!(hosted_plan: free_plan) }
          stub_feature_flags(artifact_registry_billing_state_driver: true)

          expect { execute }.to enqueue_lapse_mails([organization.id, owner.id, 14.days.from_now.to_date, payer.id])
          expect(mapping.reload).to have_attributes(lapse_notice_sent_at: Time.current,
            suspension_date: 14.days.from_now.to_date, suspension_notice_sent_at: nil)
          expect(suspension_calls).to be_empty
        end

        it 'clears the suspension notice of the earlier lapse, lifts its suspension until the new suspension ' \
          'date, and then sends both notices again', :aggregate_failures do
          payer = owned_by(lapse(changed_at: 60.days.ago), owner)
          stub_read(mapping, status: 'active', billing_entity_id: payer.id)

          expect { at_time(60.days.ago) { execute } }
            .to enqueue_lapse_mails([organization.id, owner.id, anything, payer.id]).and enqueue_suspension_mails
          expect { at_time(46.days.ago) { execute } }
            .to enqueue_suspension_mails([organization.id, owner.id, payer.id]).and enqueue_lapse_mails

          stub_read(mapping, status: 'suspended', billing_entity_id: payer.id)
          stub_feature_flags(artifact_registry_billing_state_driver: false)

          expect do
            at_time(40.days.ago) do
              renew(payer)
              execute
            end
          end.not_to have_enqueued_mail

          at_time(5.days.ago) { payer.gitlab_subscription.update!(hosted_plan: free_plan) }
          stub_feature_flags(artifact_registry_billing_state_driver: true)

          expect { execute }
            .to enqueue_lapse_mails([organization.id, owner.id, 14.days.from_now.to_date, payer.id])
            .and enqueue_suspension_mails
          expect(mapping.reload).to have_attributes(lapse_notice_sent_at: Time.current,
            suspension_date: 14.days.from_now.to_date, suspension_notice_sent_at: nil)
          expect(suspension_calls).to eq([[:suspend, mapping.ar_namespace_id], [:unsuspend, mapping.ar_namespace_id]])

          stub_read(mapping, status: 'active', billing_entity_id: payer.id)

          expect { at_time(14.days.from_now) { execute } }
            .to enqueue_suspension_mails([organization.id, owner.id, payer.id])
          expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id, mapping.ar_namespace_id])
          expect(mapping.reload.suspension_notice_sent_at).to eq(14.days.from_now)
        end
      end

      context 'when the driver flag is on for another organization only' do
        let_it_be(:other_mapping) do
          create(:artifact_registry_namespace_mapping, organization: create(:organization))
        end

        before do
          stub_feature_flags(artifact_registry_billing_state_driver: other_mapping.organization)
        end

        it 'sends and records no notice for the organization the flag is off for in a run', :aggregate_failures do
          stub_read(mapping, status: 'active', billing_entity_id: owned_by(lapse(changed_at: 30.days.ago), owner).id)
          stub_read(other_mapping, status: 'active',
            billing_entity_id: owned_by(lapse(changed_at: 30.days.ago), second_owner).id)

          expect { execute }
            .to enqueue_lapse_mails([other_mapping.organization_id, second_owner.id, anything, anything])
          expect(mapping.reload).to have_attributes(lapse_notice_sent_at: nil, suspension_date: nil)
        end

        it 'sends and records no notice for the organization the flag is off for in the renewal trigger',
          :aggregate_failures do
          make_due
          stub_read(mapping, status: 'suspended', billing_entity_id: owned_by(lapsed_payer, owner).id)

          expect { execute(:renewal, mappings: renewal_mappings) }.not_to have_enqueued_mail
          expect(mapping.reload.suspension_notice_sent_at).to be_nil
        end
      end
    end

    describe 'an unusable billing anchor' do
      where(:case_name, :billing_entity_type, :billing_entity_id) do
        'no anchor'              | nil                | nil
        'an unhandled type'      | 'organization'     | ref(:current_payer_id)
        'a deleted group'        | 'top_level_group'  | ref(:missing_group_id)
        'a no longer top-level group' | 'top_level_group' | ref(:subgroup_id)
        'a group with no billing entity id' | 'top_level_group' | nil
      end

      with_them do
        let(:current_payer_id) { current_payer.id }
        let(:missing_group_id) { non_existing_record_id }
        let(:subgroup_id) { create(:group, parent: current_payer).id }

        it 'makes no condition call and no resolve call, and counts the namespace', :aggregate_failures do
          make_due
          stub_read(mapping, status: 'suspended', billing_entity_type: billing_entity_type,
            billing_entity_id: billing_entity_id)

          response = execute

          expect(calls).to be_empty
          expect(response.payload[:counts]).to include(unusable_billing_anchor: 1)
        end

        it 'does not lift a limit block while the usage-limit flag is on' do
          stub_read(mapping, status: 'limit_blocked', billing_entity_type: billing_entity_type,
            billing_entity_id: billing_entity_id)

          execute

          expect(calls).to be_empty
        end

        it 'lifts a limit block while the usage-limit flag is off for the organization', :aggregate_failures do
          stub_feature_flags(artifact_registry_usage_limit_block: false)
          stub_read(mapping, status: 'limit_blocked', billing_entity_type: billing_entity_type,
            billing_entity_id: billing_entity_id)

          execute

          expect(condition_calls(:unlimit_block)).to eq([mapping.ar_namespace_id])
          expect(condition_calls(:resolve)).to be_empty
        end
      end
    end

    describe 'the limit arm of a run' do
      it 'resolves the payer the billing anchor names' do
        stub_read(mapping, status: 'active', billing_entity_id: current_payer.id)

        execute

        expect(condition_calls(:resolve)).to eq([current_payer.id])
      end

      context 'with a blocked verdict' do
        where(:block_reason) { %w[usage_not_allowed overage_terms_not_accepted] }

        with_them do
          let(:resolve_verdict) { verdict(:blocked, status: 402, block_reason: block_reason) }

          it 'limit-blocks an active namespace by its UUID' do
            stub_read(mapping, status: 'active', billing_entity_id: current_payer.id)

            execute

            expect(condition_calls(:limit_block)).to eq([mapping.ar_namespace_id])
          end
        end

        context 'when the status already is limit_blocked' do
          let(:resolve_verdict) { verdict(:blocked, status: 402, block_reason: 'usage_not_allowed') }

          it 'makes no limit call' do
            stub_read(mapping, status: 'limit_blocked', billing_entity_id: current_payer.id)

            execute

            expect(limit_calls).to be_empty
          end
        end

        context 'when the status is one the driver does not recognize' do
          let(:resolve_verdict) { verdict(:blocked, status: 402, block_reason: 'usage_not_allowed') }

          it 'still limit-blocks the namespace' do
            stub_read(mapping, status: 'quarantined', billing_entity_id: current_payer.id)

            execute

            expect(condition_calls(:limit_block)).to eq([mapping.ar_namespace_id])
          end
        end
      end

      context 'with an allowed verdict' do
        it 'lifts the limit block of a limit-blocked namespace by its UUID' do
          stub_read(mapping, status: 'limit_blocked', billing_entity_id: current_payer.id)

          execute

          expect(condition_calls(:unlimit_block)).to eq([mapping.ar_namespace_id])
        end

        it 'makes no limit call for an active namespace' do
          stub_read(mapping, status: 'active', billing_entity_id: current_payer.id)

          execute

          expect(limit_calls).to be_empty
        end

        it 'never lifts the limit block of a namespace whose status it does not recognize' do
          stub_read(mapping, status: 'quarantined', billing_entity_id: current_payer.id)

          execute

          expect(limit_calls).to be_empty
        end
      end

      context 'when a higher-precedence status masks the limit block' do
        where(:status, :verdict_kind, :expected_call) do
          'suspended' | :blocked | :limit_block
          'disabled'  | :blocked | :limit_block
          'blocked'   | :blocked | :limit_block
          'deleted'   | :blocked | :limit_block
          'purged'    | :blocked | :limit_block
          'suspended' | :allowed | :unlimit_block
          'disabled'  | :allowed | :unlimit_block
          'blocked'   | :allowed | :unlimit_block
          'deleted'   | :allowed | :unlimit_block
          'purged'    | :allowed | :unlimit_block
        end

        with_them do
          let(:resolve_verdict) { verdict(verdict_kind, status: verdict_kind == :allowed ? 200 : 402) }

          it 'applies or lifts the limit block anyway' do
            stub_read(mapping, status: status, billing_entity_id: renewed_payer.id)

            execute

            expect(limit_calls).to eq([[expected_call, mapping.ar_namespace_id]])
          end
        end
      end

      context 'with an unknown verdict' do
        where(:status, :block_reason, :reason_label) do
          402 | 'no_billable_source_error' | 'no_billable_source_error'
          403 | 'community_plan_error' | 'community_plan_error'
          402 | 'amazon_q_plan_error' | 'amazon_q_plan_error'
          403 | 'resolution_error' | 'resolution_error'
          403 | 'usage_not_allowed' | 'usage_not_allowed'
          402 | 'a_reason_added_later' | 'other'
          402 | nil | ''
          401 | nil | ''
          422 | nil | ''
          503 | nil | ''
          429 | nil | ''
          nil | nil | ''
        end

        with_them do
          let(:resolve_verdict) { verdict(:unknown, status: status, block_reason: block_reason) }

          it 'makes no limit call and counts the answer by status and reason', :aggregate_failures do
            stub_read(mapping, status: 'limit_blocked', billing_entity_id: current_payer.id)

            execute

            expect(limit_calls).to be_empty
            expect(unknown_counter).to have_received(:increment)
              .with(hash_including(mode: 'run', status: status.to_s, block_reason: reason_label))
          end
        end
      end

      describe 'the counted-fault series' do
        let_it_be_with_reload(:second_mapping) do
          create(:artifact_registry_namespace_mapping, organization: create(:organization))
        end

        let_it_be_with_reload(:third_mapping) do
          create(:artifact_registry_namespace_mapping, organization: create(:organization))
        end

        before do
          [mapping, second_mapping, third_mapping].each do |target|
            stub_read(target, status: 'active', billing_entity_id: current_payer.id)
          end
        end

        it 'counts the run as faulted when an answer counts toward the alert' do
          allow(resolver).to receive(:resolve).and_return(
            verdict(:unknown, status: 429, alerting: true),
            verdict(:allowed, status: 200),
            verdict(:unknown, status: 402, block_reason: 'community_plan_error', alerting: false)
          )

          execute

          expect(run_counter).to have_received(:increment).with(faulted: 'true')
        end

        it 'counts the run as not faulted after a run with no counted fault' do
          execute

          expect(run_counter).to have_received(:increment).with(faulted: 'false')
        end

        it 'counts the run as not faulted when every unknown answer is a namespace verdict' do
          allow(resolver).to receive(:resolve)
            .and_return(verdict(:unknown, status: 402, block_reason: 'community_plan_error', alerting: false))

          execute

          expect(run_counter).to have_received(:increment).with(faulted: 'false')
        end

        it 'is not advanced by a lift sweep', :aggregate_failures do
          [mapping, second_mapping, third_mapping].each do |target|
            target.update!(limit_block_recorded_at: 2.hours.ago)
            stub_read(target, status: 'limit_blocked', billing_entity_id: current_payer.id)
          end
          allow(resolver).to receive(:resolve).and_return(verdict(:unknown, status: 503, alerting: true))

          execute(:sweep)

          expect(run_counter).not_to have_received(:increment)
          expect(unknown_counter).to have_received(:increment)
            .with(hash_including(mode: 'sweep', status: '503')).exactly(3).times
        end
      end

      context 'when the usage-limit flag is off for the organization' do
        let(:resolve_verdict) { verdict(:blocked, status: 402, block_reason: 'usage_not_allowed') }

        before do
          stub_feature_flags(artifact_registry_usage_limit_block: false)
        end

        it 'makes no resolve call and no limit_block call', :aggregate_failures do
          stub_read(mapping, status: 'active', billing_entity_id: current_payer.id)

          execute

          expect(condition_calls(:resolve)).to be_empty
          expect(limit_calls).to be_empty
        end

        it 'lifts a limit block with no resolve call, while the suspension follows its own flag',
          :aggregate_failures do
          make_due
          stub_read(mapping, status: 'limit_blocked', billing_entity_id: lapsed_payer.id)

          execute

          expect(condition_calls(:resolve)).to be_empty
          expect(condition_calls(:unlimit_block)).to eq([mapping.ar_namespace_id])
          expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
        end
      end

      context 'when both rollout flags are off for the organization' do
        before do
          stub_feature_flags(artifact_registry_billing_state_driver: false, artifact_registry_usage_limit_block: false)
        end

        it 'lifts a limit block with no resolve call', :aggregate_failures do
          stub_read(mapping, status: 'limit_blocked', billing_entity_id: current_payer.id)

          execute

          expect(condition_calls(:resolve)).to be_empty
          expect(condition_calls(:unlimit_block)).to eq([mapping.ar_namespace_id])
        end
      end

      context 'when the driver flag is off and the usage-limit flag is on for the organization' do
        let(:resolve_verdict) { verdict(:blocked, status: 402, block_reason: 'usage_not_allowed') }

        before do
          stub_feature_flags(artifact_registry_billing_state_driver: false)
        end

        it 'still makes the resolve call and the limit call', :aggregate_failures do
          stub_read(mapping, status: 'active', billing_entity_id: current_payer.id)

          execute

          expect(condition_calls(:resolve)).to eq([current_payer.id])
          expect(condition_calls(:limit_block)).to eq([mapping.ar_namespace_id])
        end
      end

      context 'when the usage-limit flag is on for one organization only' do
        let_it_be(:other_mapping) do
          create(:artifact_registry_namespace_mapping, organization: create(:organization))
        end

        let(:resolve_verdict) { verdict(:blocked, status: 402, block_reason: 'usage_not_allowed') }

        before do
          stub_feature_flags(artifact_registry_usage_limit_block: organization)
          stub_read(mapping, status: 'active', billing_entity_id: current_payer.id)
          stub_read(other_mapping, status: 'active', billing_entity_id: current_payer.id)
        end

        it 'limit-blocks only the namespace of that organization' do
          execute

          expect(condition_calls(:limit_block)).to eq([mapping.ar_namespace_id])
        end
      end

      context 'when the instance terms flag is off' do
        let(:resolve_verdict) { verdict(:blocked, status: 402, block_reason: 'usage_not_allowed') }

        before do
          stub_feature_flags(artifact_registry_instance_terms_block: false)
        end

        it 'still makes the resolve call and keeps the limit block set', :aggregate_failures do
          stub_read(mapping, status: 'limit_blocked', billing_entity_id: current_payer.id)

          execute

          expect(condition_calls(:resolve)).to eq([current_payer.id])
          expect(limit_calls).to be_empty
        end
      end
    end

    describe 'reconciling the two conditions independently' do
      it 'still suspends when the verdict is unknown', :aggregate_failures do
        make_due
        stub_read(mapping, status: 'active', billing_entity_id: lapsed_payer.id)
        allow(resolver).to receive(:resolve).and_return(verdict(:unknown, status: 503, alerting: true))

        execute

        expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
        expect(limit_calls).to be_empty
      end

      it 'makes every suspension call of a run before its first resolve call, even with every resolve call timing out',
        :aggregate_failures do
        second_mapping = create(:artifact_registry_namespace_mapping, organization: create(:organization))
        payer = lapsed_payer
        [mapping, second_mapping].each do |target|
          make_due(target)
          stub_read(target, status: 'active', billing_entity_id: payer.id)
        end
        allow(resolver).to receive(:resolve) do |root_namespace_id:|
          calls << [:resolve, root_namespace_id]
          verdict(:unknown, alerting: true)
        end

        execute

        first_resolve = calls.index { |call| call.first == :resolve }
        last_suspend = calls.rindex { |call| call.first == :suspend }

        expect(condition_calls(:suspend)).to contain_exactly(mapping.ar_namespace_id, second_mapping.ar_namespace_id)
        expect(condition_calls(:resolve).size).to eq(2)
        expect(last_suspend).to be < first_resolve
      end
    end

    describe 'failures' do
      let_it_be_with_reload(:second_mapping) do
        create(:artifact_registry_namespace_mapping, organization: create(:organization))
      end

      let(:resolve_verdict) { verdict(:blocked, status: 402, block_reason: 'usage_not_allowed') }

      before do
        make_due
        make_due(second_mapping)
        stub_read(mapping, status: 'active', billing_entity_id: lapsed_payer.id)
        stub_read(second_mapping, status: 'active', billing_entity_id: lapsed_payer.id)
      end

      context 'when the namespace read fails' do
        where(:error_class, :status) do
          ArtifactRegistry::Client::UnavailableError   | 503
          ArtifactRegistry::Client::UnavailableError   | 429
          ArtifactRegistry::Client::AuthorizationError | 401
          ArtifactRegistry::Client::ApiError           | 400
        end

        with_them do
          it 'makes no call for that namespace, counts and logs it, and continues the run', :aggregate_failures do
            allow(client).to receive(:namespace).with(uuid: mapping.ar_namespace_id)
              .and_raise(error_class.new('read failed', status: status))

            response = execute

            expect(calls.select { |call| call.last == mapping.ar_namespace_id }).to be_empty
            expect(condition_calls(:resolve).size).to eq(1)
            expect(condition_calls(:suspend)).to eq([second_mapping.ar_namespace_id])
            expect(response.payload[:counts]).to include(failed_call: 1)
            expect(logger).to have_received(:warn).with(
              hash_including(Labkit::Fields::GL_ORGANIZATION_ID => organization.id,
                ar_namespace_id: mapping.ar_namespace_id)
            )
          end
        end
      end

      context 'when the suspend call fails' do
        where(:error_class, :status) do
          ArtifactRegistry::Client::UnavailableError | 503
          ArtifactRegistry::Client::ApiError         | 404
        end

        with_them do
          it 'still makes the limit call for that namespace, counts the failure, and continues the run',
            :aggregate_failures do
            allow(client).to receive(:suspend).with(uuid: mapping.ar_namespace_id)
              .and_raise(error_class.new('suspend failed', status: status))

            response = execute

            expect(condition_calls(:suspend)).to eq([second_mapping.ar_namespace_id])
            expect(condition_calls(:limit_block)).to include(mapping.ar_namespace_id)
            expect(response.payload[:counts]).to include(failed_call: 1)
          end

          it 'sends and records no suspension notice for that namespace', :aggregate_failures do
            owned_by(lapsed_payer, create(:user))
            allow(client).to receive(:suspend).with(uuid: mapping.ar_namespace_id)
              .and_raise(error_class.new('suspend failed', status: status))

            expect { execute }
              .to enqueue_suspension_mails([second_mapping.organization_id, anything, anything])
            expect(mapping.reload.suspension_notice_sent_at).to be_nil
          end
        end
      end

      it 'continues the run when a limit call fails', :aggregate_failures do
        allow(client).to receive(:limit_block).with(uuid: mapping.ar_namespace_id)
          .and_raise(ArtifactRegistry::Client::UnavailableError.new('unavailable', status: 503))

        response = execute

        expect(response.payload[:counts]).to include(failed_call: 1)
        expect(condition_calls(:limit_block)).to eq([second_mapping.ar_namespace_id])
      end

      it 'retries a failed call on the next run' do
        allow(client).to receive(:suspend).with(uuid: mapping.ar_namespace_id)
          .and_raise(ArtifactRegistry::Client::UnavailableError.new('unavailable', status: 503))

        execute
        execute

        expect(client).to have_received(:suspend).with(uuid: mapping.ar_namespace_id).twice
      end
    end

    context 'when the registry does not resolve the namespace' do
      it 'leaves it alone, keeps its mapping row, and counts it', :aggregate_failures do
        make_due
        allow(client).to receive(:namespace).with(uuid: mapping.ar_namespace_id).and_return(nil)

        response = execute

        expect(calls).to be_empty
        expect(ArtifactRegistry::NamespaceMapping.exists?(mapping.id)).to be(true)
        expect(response.payload[:counts]).to include(unresolved_namespace: 1)
      end
    end

    describe 'the credential and the log record' do
      it 'builds every client with no user' do
        make_due
        stub_read(mapping, status: 'active', billing_entity_id: lapsed_payer.id)

        execute

        expect(client_options).not_to be_empty
        expect(client_options).to all(satisfy { |options| options[:current_user].nil? })
      end

      it 'logs each condition call with the organization and the namespace UUID and no user', :aggregate_failures do
        make_due
        stub_read(mapping, status: 'active', billing_entity_id: lapsed_payer.id)

        execute

        expect(logger).to have_received(:info).with(
          hash_including(Labkit::Fields::GL_ORGANIZATION_ID => organization.id,
            ar_namespace_id: mapping.ar_namespace_id)
        )
        expect(logger).not_to have_received(:info).with(hash_including(Labkit::Fields::GL_USER_ID))
      end
    end

    describe 'the driver feature flag' do
      let_it_be(:other_organization) { create(:organization) }
      let_it_be_with_reload(:other_mapping) do
        create(:artifact_registry_namespace_mapping, organization: other_organization)
      end

      before do
        make_due
        make_due(other_mapping)
        stub_read(mapping, status: 'active', billing_entity_id: lapsed_payer.id)
        stub_read(other_mapping, status: 'active', billing_entity_id: lapsed_payer.id)
      end

      it 'makes no suspension call for an organization the flag is off for in a run' do
        stub_feature_flags(artifact_registry_billing_state_driver: false)

        execute

        expect(suspension_calls).to be_empty
      end

      it 'makes no suspension call for an organization the flag is off for in the renewal trigger' do
        stub_feature_flags(artifact_registry_billing_state_driver: false)
        stub_read(mapping, status: 'suspended', billing_entity_id: renewed_payer.id)

        execute(:renewal, mappings: renewal_mappings)

        expect(suspension_calls).to be_empty
      end

      it 'acts on the one organization the flag is on for' do
        stub_feature_flags(artifact_registry_billing_state_driver: organization)

        execute

        expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
      end
    end

    describe 'the renewal trigger' do
      let(:resolve_verdict) { verdict(:blocked, status: 402, block_reason: 'usage_not_allowed') }

      it 'unsuspends the renewed namespace without waiting for the next run' do
        stub_read(mapping, status: 'suspended', billing_entity_id: renewed_payer.id)

        execute(:renewal, mappings: renewal_mappings)

        expect(condition_calls(:unsuspend)).to eq([mapping.ar_namespace_id])
      end

      it 'sends no notice for a lapsed namespace, so the next run sends it', :aggregate_failures do
        owner = create(:user)
        stub_read(mapping, status: 'active', billing_entity_id: owned_by(lapsed_payer, owner).id)

        expect { execute(:renewal, mappings: renewal_mappings) }.not_to have_enqueued_mail
        expect(mapping.reload).to have_attributes(lapse_notice_sent_at: nil, suspension_date: nil,
          suspension_notice_sent_at: nil)
      end

      it 'sends no suspension notice for a namespace due for suspension, so the next run sends it',
        :aggregate_failures do
        make_due
        owner = create(:user)
        stub_read(mapping, status: 'suspended', billing_entity_id: owned_by(lapsed_payer, owner).id)

        expect { execute(:renewal, mappings: renewal_mappings) }.not_to have_enqueued_mail
        expect(suspension_calls).to be_empty
        expect(mapping.reload.suspension_notice_sent_at).to be_nil
      end

      it 'makes no suspend call for an active namespace due for suspension while the plan is still lapsed, ' \
        'so the next run suspends it and sends the suspension notice', :aggregate_failures do
        make_due
        owner = create(:user)
        payer = owned_by(lapsed_payer, owner)
        stub_read(mapping, status: 'active', billing_entity_id: payer.id)

        expect { execute(:renewal, mappings: renewal_mappings) }.not_to have_enqueued_mail
        expect(suspension_calls).to be_empty
        expect(mapping.reload.suspension_notice_sent_at).to be_nil

        expect { execute }.to enqueue_suspension_mails([organization.id, owner.id, payer.id])
        expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
      end

      it 'makes no unsuspend call for a suspended namespace with no lapse notice while the plan is still lapsed',
        :aggregate_failures do
        stub_read(mapping, status: 'suspended', billing_entity_id: owned_by(lapsed_payer, create(:user)).id)

        expect { execute(:renewal, mappings: renewal_mappings) }.not_to have_enqueued_mail
        expect(suspension_calls).to be_empty
        expect(mapping.reload).to have_attributes(lapse_notice_sent_at: nil, suspension_date: nil)
      end

      it 'skips a namespace it cannot read', :aggregate_failures do
        allow(client).to receive(:namespace).with(uuid: mapping.ar_namespace_id).and_return(nil)

        response = execute(:renewal, mappings: renewal_mappings)

        expect(calls).to be_empty
        expect(response.payload[:counts]).to include(unresolved_namespace: 1)
      end

      it 'makes no resolve call and no limit call', :aggregate_failures do
        stub_read(mapping, status: 'limit_blocked', billing_entity_id: renewed_payer.id)

        execute(:renewal, mappings: renewal_mappings)

        expect(condition_calls(:resolve)).to be_empty
        expect(limit_calls).to be_empty
      end
    end

    describe 'the lift sweep' do
      def record_block(target = mapping)
        target.update!(limit_block_recorded_at: 2.hours.ago)
      end

      it 'lifts the limit block of a limit-blocked namespace on an allowed verdict', :aggregate_failures do
        record_block
        stub_read(mapping, status: 'limit_blocked', billing_entity_id: current_payer.id)

        execute(:sweep)

        expect(condition_calls(:resolve)).to eq([current_payer.id])
        expect(condition_calls(:unlimit_block)).to eq([mapping.ar_namespace_id])
      end

      context 'when the namespace does not report limit_blocked' do
        where(:status) { %w[active suspended disabled] }

        with_them do
          it 'makes no resolve call' do
            record_block
            stub_read(mapping, status: status, billing_entity_id: current_payer.id)

            execute(:sweep)

            expect(calls).to be_empty
          end
        end
      end

      it 'makes no call on a blocked verdict' do
        record_block
        stub_read(mapping, status: 'limit_blocked', billing_entity_id: current_payer.id)
        allow(resolver).to receive(:resolve)
          .and_return(verdict(:blocked, status: 402, block_reason: 'usage_not_allowed'))

        execute(:sweep)

        expect(limit_calls).to be_empty
      end

      it 'makes no suspension call for a namespace due for suspension' do
        make_due
        record_block
        stub_read(mapping, status: 'limit_blocked', billing_entity_id: lapsed_payer.id)

        execute(:sweep)

        expect(suspension_calls).to be_empty
      end

      it 'makes no call and no read while the usage-limit flag is off', :aggregate_failures do
        stub_feature_flags(artifact_registry_usage_limit_block: false)
        record_block
        stub_read(mapping, status: 'limit_blocked', billing_entity_id: current_payer.id)

        execute(:sweep)

        expect(calls).to be_empty
        expect(client).not_to have_received(:namespace)
      end

      context 'when the usage-limit flag is on for one organization only' do
        let_it_be_with_reload(:other_mapping) do
          create(:artifact_registry_namespace_mapping, organization: create(:organization))
        end

        before do
          stub_feature_flags(artifact_registry_usage_limit_block: organization)
          # Both carry a record, so only the flag keeps the other organization's namespace unread.
          record_block(mapping)
          record_block(other_mapping)
          stub_read(mapping, status: 'limit_blocked', billing_entity_id: current_payer.id)
          stub_read(other_mapping, status: 'limit_blocked', billing_entity_id: current_payer.id)
        end

        it 'reads and lifts only the namespace of that organization', :aggregate_failures do
          execute(:sweep)

          expect(condition_calls(:unlimit_block)).to eq([mapping.ar_namespace_id])
          expect(client).not_to have_received(:namespace).with(uuid: other_mapping.ar_namespace_id)
        end
      end
    end

    describe 'the recorded limit block' do
      def record_block(target = mapping)
        target.update!(limit_block_recorded_at: 2.hours.ago)
      end

      def recorded_at(target = mapping)
        target.reload.limit_block_recorded_at
      end

      def stored_recorded_at(target = mapping)
        ArtifactRegistry::NamespaceMapping.find(target.id).limit_block_recorded_at
      end

      context 'with a blocked verdict' do
        let(:resolve_verdict) { verdict(:blocked, status: 402, block_reason: 'usage_not_allowed') }

        before do
          stub_read(mapping, status: 'active', billing_entity_id: current_payer.id)
        end

        it 'records the block on the mapping before the limit_block call', :aggregate_failures do
          recorded_at_call = nil
          allow(client).to receive(:limit_block) do |uuid:|
            calls << [:limit_block, uuid]
            recorded_at_call = stored_recorded_at
            ArtifactRegistry::Namespace.new('id' => uuid, 'status' => 'limit_blocked')
          end

          execute

          expect(condition_calls(:limit_block)).to eq([mapping.ar_namespace_id])
          expect(recorded_at_call).to be_like_time(Time.current)
          expect(recorded_at).to be_like_time(Time.current)
        end

        it 'keeps the time already recorded on a repeated limit_block call', :aggregate_failures do
          record_block

          execute

          expect(condition_calls(:limit_block)).to eq([mapping.ar_namespace_id])
          expect(recorded_at).to be_like_time(2.hours.ago)
        end

        it 'leaves the record set when the limit_block call fails', :aggregate_failures do
          allow(client).to receive(:limit_block)
            .and_raise(ArtifactRegistry::Client::UnavailableError.new('unavailable', status: 503))

          response = execute

          expect(recorded_at).to be_like_time(Time.current)
          expect(response.payload[:counts]).to include(failed_call: 1)
        end

        it 'skips the limit_block call and counts the failure when the record cannot be written',
          :aggregate_failures do
          allow_next_found_instance_of(ArtifactRegistry::NamespaceMapping) do |found|
            allow(found).to receive(:update_columns).and_raise(ActiveRecord::StatementInvalid, 'write failed')
          end
          expect(Gitlab::ErrorTracking).to receive(:track_exception)
            .with(instance_of(ActiveRecord::StatementInvalid), hash_including(action: :write_limit_block_record))

          response = execute

          expect(limit_calls).to be_empty
          expect(recorded_at).to be_nil
          expect(response.payload[:counts].values.sum).to eq(1)
        end
      end

      context 'with an allowed verdict' do
        it 'clears the record only after lifting the block of a limit-blocked namespace', :aggregate_failures do
          recorded_at_call = nil
          allow(client).to receive(:unlimit_block) do |uuid:|
            calls << [:unlimit_block, uuid]
            recorded_at_call = stored_recorded_at
            ArtifactRegistry::Namespace.new('id' => uuid, 'status' => 'active')
          end
          record_block
          stub_read(mapping, status: 'limit_blocked', billing_entity_id: current_payer.id)

          execute

          expect(condition_calls(:unlimit_block)).to eq([mapping.ar_namespace_id])
          expect(recorded_at_call).to be_like_time(2.hours.ago)
          expect(recorded_at).to be_nil
        end

        it 'clears the record after lifting a block that a higher-precedence status masks', :aggregate_failures do
          record_block
          stub_read(mapping, status: 'suspended', billing_entity_id: current_payer.id)

          execute

          expect(limit_calls).to eq([[:unlimit_block, mapping.ar_namespace_id]])
          expect(recorded_at).to be_nil
        end

        it 'lifts and clears a recorded block the registry never took, for an active namespace',
          :aggregate_failures do
          record_block
          stub_read(mapping, status: 'active', billing_entity_id: current_payer.id)

          execute

          expect(condition_calls(:unlimit_block)).to eq([mapping.ar_namespace_id])
          expect(recorded_at).to be_nil
        end

        it 'never lifts a recorded block of a namespace whose status it does not recognize', :aggregate_failures do
          record_block
          stub_read(mapping, status: 'quarantined', billing_entity_id: current_payer.id)

          execute

          expect(limit_calls).to be_empty
          expect(recorded_at).to be_like_time(2.hours.ago)
        end

        it 'leaves the record set when the unlimit_block call fails, even if the failure log returns a truthy value',
          :aggregate_failures do
          allow(logger).to receive(:warn).and_return(true)
          allow(client).to receive(:unlimit_block)
            .and_raise(ArtifactRegistry::Client::UnavailableError.new('unavailable', status: 503))
          record_block
          stub_read(mapping, status: 'limit_blocked', billing_entity_id: current_payer.id)

          response = execute

          expect(recorded_at).to be_like_time(2.hours.ago)
          expect(response.payload[:counts]).to include(failed_call: 1)
        end

        it 'counts and reports the failure and keeps the record when the clear cannot be written',
          :aggregate_failures do
          record_block
          stub_read(mapping, status: 'limit_blocked', billing_entity_id: current_payer.id)
          allow_next_found_instance_of(ArtifactRegistry::NamespaceMapping) do |found|
            allow(found).to receive(:update_columns).and_raise(ActiveRecord::StatementInvalid, 'write failed')
          end
          expect(Gitlab::ErrorTracking).to receive(:track_exception)
            .with(instance_of(ActiveRecord::StatementInvalid), hash_including(action: :write_limit_block_record))

          response = execute

          expect(condition_calls(:unlimit_block)).to eq([mapping.ar_namespace_id])
          expect(recorded_at).to be_like_time(2.hours.ago)
          expect(response.payload[:counts]).to include(failed_call: 1)
        end
      end

      context 'with an unknown verdict' do
        let(:resolve_verdict) { verdict(:unknown, status: 503, alerting: true) }

        it 'makes no limit call and keeps the record', :aggregate_failures do
          record_block
          stub_read(mapping, status: 'active', billing_entity_id: current_payer.id)

          execute

          expect(limit_calls).to be_empty
          expect(recorded_at).to be_like_time(2.hours.ago)
        end
      end

      context 'when the usage-limit flag is rolled back in full' do
        let_it_be(:unrecorded_mapping) do
          create(:artifact_registry_namespace_mapping, organization: create(:organization))
        end

        before do
          stub_feature_flags(artifact_registry_usage_limit_block: false)
        end

        it 'lifts every block in a run, recorded or not, and clears the record', :aggregate_failures do
          record_block
          stub_read(mapping, status: 'limit_blocked', billing_entity_id: current_payer.id)
          stub_read(unrecorded_mapping, status: 'limit_blocked', billing_entity_id: current_payer.id)

          execute

          expect(condition_calls(:resolve)).to be_empty
          expect(condition_calls(:unlimit_block))
            .to contain_exactly(mapping.ar_namespace_id, unrecorded_mapping.ar_namespace_id)
          expect(recorded_at).to be_nil
        end

        it 'keeps the record of a namespace that reports active, with no limit call', :aggregate_failures do
          record_block
          stub_read(mapping, status: 'active', billing_entity_id: current_payer.id)
          stub_read(unrecorded_mapping, status: 'active', billing_entity_id: current_payer.id)

          execute

          expect(limit_calls).to be_empty
          expect(recorded_at).to be_like_time(2.hours.ago)
        end

        it 'makes no read in a lift sweep, even for a mapping that carries a record', :aggregate_failures do
          record_block
          stub_read(mapping, status: 'limit_blocked', billing_entity_id: current_payer.id)
          stub_read(unrecorded_mapping, status: 'limit_blocked', billing_entity_id: current_payer.id)

          execute(:sweep)

          expect(client).not_to have_received(:namespace)
          expect(calls).to be_empty
        end
      end

      context 'in a lift sweep' do
        let_it_be(:unrecorded_mapping) do
          create(:artifact_registry_namespace_mapping, organization: create(:organization))
        end

        before do
          stub_read(unrecorded_mapping, status: 'limit_blocked', billing_entity_id: current_payer.id)
        end

        it 'reads and lifts only the mappings that carry a record, and clears the record', :aggregate_failures do
          record_block
          stub_read(mapping, status: 'limit_blocked', billing_entity_id: current_payer.id)

          execute(:sweep)

          expect(client).to have_received(:namespace).with(uuid: mapping.ar_namespace_id)
          expect(client).not_to have_received(:namespace).with(uuid: unrecorded_mapping.ar_namespace_id)
          expect(condition_calls(:resolve)).to eq([current_payer.id])
          expect(condition_calls(:unlimit_block)).to eq([mapping.ar_namespace_id])
          expect(recorded_at).to be_nil
        end

        it 'makes no registry read when no mapping carries a record', :aggregate_failures do
          stub_read(mapping, status: 'limit_blocked', billing_entity_id: current_payer.id)

          execute(:sweep)

          expect(client).not_to have_received(:namespace)
          expect(calls).to be_empty
        end

        it 'reconciles nothing for a recorded block the registry never took, and keeps the record',
          :aggregate_failures do
          record_block
          stub_read(mapping, status: 'active', billing_entity_id: current_payer.id)

          execute(:sweep)

          expect(calls).to be_empty
          expect(recorded_at).to be_like_time(2.hours.ago)
        end
      end
    end
  end

  context 'on Self-Managed and Dedicated', :without_license do
    let(:anchor_group) { create(:group, organization: organization) }
    let(:resolve_verdict) { verdict(:blocked, status: 402, block_reason: 'usage_not_allowed') }

    before do
      License.reset_current
    end

    after do
      License.reset_current
    end

    def install_license(starts_at:, expires_at:, plan: License::PREMIUM_PLAN)
      data = build(:gitlab_license, plan: plan, starts_at: starts_at.to_date, expires_at: expires_at.to_date).export
      License.new(data: data).save!(validate: false)
      License.reset_current
    end

    # @note Only a GitLab or Jihulab team license carries no expiry date, so the licensee names one.
    def install_license_without_expiry(starts_at:, plan: License::STARTER_PLAN)
      licensee = { 'Name' => 'Test User', 'Email' => 'test@gitlab.com', 'Company' => 'GitLab Inc' }
      license = build(:gitlab_license, plan: plan, starts_at: starts_at.to_date, expires_at: nil, licensee: licensee)
      License.new(data: license.export).save!(validate: false)
      License.reset_current
    end

    def install_trial_license
      create(:license, :ultimate_trial)
      License.reset_current
    end

    def make_due(target = mapping)
      target.update!(lapse_notice_sent_at: 30.days.ago, suspension_date: 16.days.ago.to_date)
    end

    context 'when the instance license includes the registry' do
      before do
        install_license(starts_at: 1.year.ago, expires_at: 6.months.from_now)
      end

      it 'unsuspends a suspended namespace' do
        stub_read(mapping, status: 'suspended', billing_entity_id: anchor_group.id)

        execute

        expect(condition_calls(:unsuspend)).to eq([mapping.ar_namespace_id])
      end

      it 'leaves an active namespace alone' do
        stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)

        execute

        expect(suspension_calls).to be_empty
      end

      it 'keeps the suspension date nil' do
        stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)

        execute

        expect(mapping.reload.suspension_date).to be_nil
      end

      it 'clears a stored suspension date' do
        mapping.update_column(:suspension_date, 3.days.from_now.to_date)
        stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)

        execute

        expect(mapping.reload.suspension_date).to be_nil
      end

      it 'counts the run as not faulted' do
        stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)

        execute

        expect(run_counter).to have_received(:increment).with(faulted: 'false')
      end
    end

    context 'when the instance license lapsed less than 14 days ago' do
      it 'makes no suspension call and records the suspension date 14 days after the lapse notice',
        :aggregate_failures do
        install_license(starts_at: 1.year.ago, expires_at: 5.days.ago)
        stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)

        execute

        expect(suspension_calls).to be_empty
        expect(mapping.reload.suspension_date).to eq(14.days.from_now.to_date)
      end
    end

    context 'when the instance license lapsed on the grace period boundary' do
      let(:noon) { Time.utc(2026, 1, 15, 12, 0, 0) }

      # @note The first run sees the lapse the day after the expiry, so the lapse notice adds no delay.
      def first_run_after(expires_at)
        at_time(expires_at.in_time_zone('UTC').noon + 1.day) do
          install_license(starts_at: 1.year.ago.to_date, expires_at: expires_at)
          stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)

          execute
        end
      end

      it 'records the suspension date 15 days after the expiry and makes no suspension call on the 14th day',
        :aggregate_failures do
        expires_at = (noon - 14.days).to_date
        first_run_after(expires_at)

        at_time(noon) do
          License.reset_current
          execute

          expect(mapping.reload.suspension_date).to eq(expires_at + 15.days)
          expect(suspension_calls).to be_empty
        end
      end

      it 'suspends the namespace on the 15th day after the expiry' do
        expires_at = (noon - 15.days).to_date
        first_run_after(expires_at)

        at_time(noon) do
          License.reset_current
          execute

          expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
        end
      end
    end

    context 'when the instance license lapsed past its grace period' do
      before do
        install_license(starts_at: 1.year.ago, expires_at: 30.days.ago)
        make_due
      end

      it 'suspends the namespace by its UUID' do
        stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)

        execute

        expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
      end

      it 'reads the instance license for an anchor that names no existing group, and suspends' do
        stub_read(mapping, status: 'active', billing_entity_id: non_existing_record_id)

        execute

        expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
      end
    end

    context 'when a license that does not include the registry replaces one that does' do
      it 'lapses on the day the new license starts, even though the old license ends later', :aggregate_failures do
        install_license(starts_at: 1.year.ago, expires_at: 6.months.from_now)
        starts_at = 3.days.ago.to_date
        install_license(starts_at: starts_at, expires_at: 1.year.from_now, plan: License::STARTER_PLAN)
        stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)

        at_time(3.days.ago) do
          License.reset_current
          execute
        end

        expect(mapping.reload.suspension_date).to eq(starts_at + 14.days)
        expect(suspension_calls).to be_empty

        at_time(11.days.from_now) { execute }

        expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
      end

      it 'lapses on the day the new license starts when both licenses start on the same day' do
        starts_at = 3.days.ago.to_date
        install_license(starts_at: starts_at, expires_at: 6.months.from_now)
        install_license(starts_at: starts_at, expires_at: 1.year.from_now, plan: License::STARTER_PLAN)
        stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)

        at_time(3.days.ago) do
          License.reset_current
          execute
        end

        expect(mapping.reload.suspension_date).to eq(starts_at + 14.days)
      end
    end

    context 'when a trial license replaces a license that lapsed' do
      before do
        install_license(starts_at: 1.year.ago, expires_at: 30.days.ago)
        install_trial_license
        make_due
      end

      it 'keeps the suspension date and suspends the namespace', :aggregate_failures do
        stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)

        execute

        expect(mapping.reload.suspension_date).to eq(16.days.ago.to_date)
        expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
      end
    end

    context 'when a trial license sits over an active paid license' do
      before do
        install_license(starts_at: 1.year.ago, expires_at: 6.months.from_now)
        install_trial_license
      end

      it 'is not due for suspension' do
        stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)

        execute

        expect(suspension_calls).to be_empty
      end
    end

    context 'when a trial license started before the paid license under it expired' do
      before do
        install_license(starts_at: 1.year.ago, expires_at: 20.days.from_now)
        data = build(:gitlab_license, :trial, plan: License::ULTIMATE_PLAN,
          starts_at: Date.current, expires_at: 60.days.from_now.to_date).export
        License.new(data: data).save!(validate: false)
        License.reset_current
      end

      it 'suspends 15 days after the paid license under the trial expires', :aggregate_failures do
        stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)
        paid_expiry = 20.days.from_now.to_date

        at_time(21.days.from_now) do
          License.reset_current
          execute

          expect(mapping.reload.suspension_date).to eq(paid_expiry + 15.days)
          expect(suspension_calls).to be_empty
        end

        at_time(35.days.from_now) do
          License.reset_current
          execute

          expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
        end
      end

      it 'does not unsuspend a suspended namespace after the trial expires', :aggregate_failures do
        # The first run after the paid license expired sent the notice, so the record belongs to this lapse.
        mapping.update!(lapse_notice_sent_at: 21.days.from_now, suspension_date: 35.days.from_now.to_date)
        stub_read(mapping, status: 'suspended', billing_entity_id: anchor_group.id)

        at_time(62.days.from_now) do
          License.reset_current
          execute

          expect(suspension_calls).to be_empty
        end
      end
    end

    context 'when a free trial starts after the lower license that replaced the registry license expires' do
      let(:notice_columns) { %w[lapse_notice_sent_at suspension_date suspension_notice_sent_at] }

      before do
        install_license(starts_at: 1.year.ago, expires_at: 20.days.from_now)
        install_license(starts_at: 3.days.ago, expires_at: 60.days.from_now, plan: License::STARTER_PLAN)
        data = build(:gitlab_license, :trial, plan: License::ULTIMATE_PLAN,
          starts_at: 70.days.from_now.to_date, expires_at: 100.days.from_now.to_date).export
        License.new(data: data).save!(validate: false)
        License.reset_current
      end

      it 'keeps a suspended namespace suspended and sends no second lapse notice', :aggregate_failures do
        create(:admin)
        mapping.update!(lapse_notice_sent_at: 3.days.ago, suspension_date: 11.days.from_now.to_date,
          suspension_notice_sent_at: 11.days.from_now)
        record = mapping.reload.attributes.slice(*notice_columns)
        stub_read(mapping, status: 'suspended', billing_entity_id: anchor_group.id)

        at_time(71.days.from_now) do
          License.reset_current

          expect { execute }.not_to have_enqueued_mail
          expect(mapping.reload.attributes.slice(*notice_columns)).to eq(record)
          expect(suspension_calls).to be_empty
        end
      end
    end

    context 'when a lower license replaces an expired license that included the registry' do
      before do
        install_license(starts_at: 1.year.ago, expires_at: 30.days.ago)
        install_license(starts_at: 3.days.ago, expires_at: 1.year.from_now, plan: License::STARTER_PLAN)
      end

      it 'does not unsuspend a suspended namespace the day after the lower license expires', :aggregate_failures do
        make_due
        stub_read(mapping, status: 'suspended', billing_entity_id: anchor_group.id)

        at_time(1.year.from_now + 1.day) do
          License.reset_current
          execute

          expect(suspension_calls).to be_empty
        end
      end
    end

    context 'when a lower license starts before the license that included the registry expires' do
      before do
        install_license(starts_at: 1.year.ago, expires_at: 20.days.from_now)
        install_license(starts_at: 3.days.ago, expires_at: 1.year.from_now, plan: License::STARTER_PLAN)
      end

      it 'keeps a suspended namespace suspended after the license under it expires', :aggregate_failures do
        # The run on the day the lower license started sent the notice, so the record belongs to this lapse.
        mapping.update!(lapse_notice_sent_at: 3.days.ago, suspension_date: 11.days.from_now.to_date)
        stub_read(mapping, status: 'suspended', billing_entity_id: anchor_group.id)

        at_time(21.days.from_now) do
          License.reset_current
          execute

          expect(suspension_calls).to be_empty
        end
      end
    end

    context 'when a lower license ended while the license that included the registry was still valid' do
      before do
        install_license(starts_at: 300.days.ago, expires_at: 10.days.ago)
        mapping.update!(lapse_notice_sent_at: 200.days.ago, suspension_date: 186.days.ago.to_date)
        stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)
      end

      it 'dates the lapse from the expiry of the registry license, so it sends the lapse notice again and makes ' \
        'no suspension call', :aggregate_failures do
        admin = create(:admin)
        install_license(starts_at: 200.days.ago, expires_at: 170.days.ago, plan: License::STARTER_PLAN)
        install_license(starts_at: 5.days.ago, expires_at: 1.year.from_now, plan: License::STARTER_PLAN)

        expect { execute }.to enqueue_lapse_mails([organization.id, admin.id, 14.days.from_now.to_date, nil])
        expect(mapping.reload).to have_attributes(lapse_notice_sent_at: Time.current,
          suspension_date: 14.days.from_now.to_date)
        expect(suspension_calls).to be_empty
      end

      it 'ignores a chain of lower licenses that all ended while the registry license was still valid',
        :aggregate_failures do
        admin = create(:admin)
        install_license(starts_at: 200.days.ago, expires_at: 180.days.ago, plan: License::STARTER_PLAN)
        install_license(starts_at: 185.days.ago, expires_at: 170.days.ago, plan: License::STARTER_PLAN)
        install_license(starts_at: 5.days.ago, expires_at: 1.year.from_now, plan: License::STARTER_PLAN)

        expect { execute }.to enqueue_lapse_mails([organization.id, admin.id, 14.days.from_now.to_date, nil])
        expect(mapping.reload).to have_attributes(lapse_notice_sent_at: Time.current,
          suspension_date: 14.days.from_now.to_date)
        expect(suspension_calls).to be_empty
      end

      it 'dates the lapse from the expiry of the registry license when no newer license is installed, so it ' \
        'sends the lapse notice again and makes no suspension call', :aggregate_failures do
        admin = create(:admin)
        install_license(starts_at: 200.days.ago, expires_at: 170.days.ago, plan: License::STARTER_PLAN)

        expect { execute }.to enqueue_lapse_mails([organization.id, admin.id, 14.days.from_now.to_date, nil])
        expect(mapping.reload).to have_attributes(lapse_notice_sent_at: Time.current,
          suspension_date: 14.days.from_now.to_date)
        expect(suspension_calls).to be_empty
      end
    end

    context 'when a free trial is current and a lower license ended while the license that included the registry ' \
      'was still valid' do
      before do
        install_license(starts_at: 300.days.ago, expires_at: 10.days.ago)
        install_license(starts_at: 200.days.ago, expires_at: 170.days.ago, plan: License::STARTER_PLAN)
        data = build(:gitlab_license, :trial, plan: License::ULTIMATE_PLAN,
          starts_at: Date.current, expires_at: 30.days.from_now.to_date).export
        License.new(data: data).save!(validate: false)
        License.reset_current
        mapping.update!(lapse_notice_sent_at: 200.days.ago, suspension_date: 186.days.ago.to_date)
        stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)
      end

      it 'dates the lapse from the expiry of the registry license, so it sends the lapse notice again and makes ' \
        'no suspension call', :aggregate_failures do
        admin = create(:admin)

        expect { execute }.to enqueue_lapse_mails([organization.id, admin.id, 14.days.from_now.to_date, nil])
        expect(mapping.reload).to have_attributes(lapse_notice_sent_at: Time.current,
          suspension_date: 14.days.from_now.to_date)
        expect(suspension_calls).to be_empty
      end
    end

    context 'when a lower license ended while a registry license with no expiry was current' do
      before do
        install_license_without_expiry(starts_at: 300.days.ago, plan: License::PREMIUM_PLAN)
        mapping.update!(lapse_notice_sent_at: 200.days.ago, suspension_date: 186.days.ago.to_date)
        stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)
      end

      it 'dates the lapse from the current lower license, so it sends the lapse notice again and makes ' \
        'no suspension call', :aggregate_failures do
        admin = create(:admin)
        install_license(starts_at: 200.days.ago, expires_at: 170.days.ago, plan: License::STARTER_PLAN)
        install_license(starts_at: 5.days.ago, expires_at: 1.year.from_now, plan: License::STARTER_PLAN)

        expect { execute }.to enqueue_lapse_mails([organization.id, admin.id, 14.days.from_now.to_date, nil])
        expect(mapping.reload).to have_attributes(lapse_notice_sent_at: Time.current,
          suspension_date: 14.days.from_now.to_date)
        expect(suspension_calls).to be_empty
      end
    end

    context 'when a lower license that never expires replaced the license that included the registry' do
      let(:admin) { create(:admin) }

      before do
        install_license(starts_at: 2.years.ago, expires_at: 20.days.ago)
        install_license_without_expiry(starts_at: 60.days.ago)
        install_license(starts_at: 10.days.ago, expires_at: 1.year.from_now, plan: License::STARTER_PLAN)
        # The notice went out after the lower license started, so the record belongs to this lapse.
        mapping.update!(lapse_notice_sent_at: 30.days.ago, suspension_date: 16.days.ago.to_date)
        stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)
      end

      it 'dates the lapse from the lower license, so it suspends the namespace and keeps the notice record',
        :aggregate_failures do
        expect { execute }.to enqueue_suspension_mails([organization.id, admin.id, nil]).and enqueue_lapse_mails

        expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
        expect(mapping.reload).to have_attributes(lapse_notice_sent_at: 30.days.ago,
          suspension_date: 16.days.ago.to_date)
      end
    end

    context 'when a chain of lower licenses replaced the license that included the registry' do
      before do
        install_license(starts_at: 300.days.ago, expires_at: 10.days.ago)
        mapping.update!(lapse_notice_sent_at: 30.days.ago, suspension_date: 16.days.ago.to_date)
        stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)
      end

      it 'dates the lapse from the first lower license when it ends after the next one starts, so it keeps the ' \
        'notice record and suspends', :aggregate_failures do
        admin = create(:admin)
        install_license(starts_at: 30.days.ago, expires_at: 20.days.ago, plan: License::STARTER_PLAN)
        install_license(starts_at: 25.days.ago, expires_at: 1.year.from_now, plan: License::STARTER_PLAN)
        record = mapping.reload.attributes.slice('lapse_notice_sent_at', 'suspension_date')

        expect { execute }.to enqueue_lapse_mails.and enqueue_suspension_mails([organization.id, admin.id, nil])
        expect(mapping.reload.attributes.slice('lapse_notice_sent_at', 'suspension_date')).to eq(record)
        expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
      end

      it 'dates the lapse from the first lower license when it expires on the day the next one starts, so it ' \
        'keeps the notice record and suspends', :aggregate_failures do
        admin = create(:admin)
        install_license(starts_at: 30.days.ago, expires_at: 25.days.ago, plan: License::STARTER_PLAN)
        install_license(starts_at: 25.days.ago, expires_at: 1.year.from_now, plan: License::STARTER_PLAN)
        record = mapping.reload.attributes.slice('lapse_notice_sent_at', 'suspension_date')

        expect { execute }.to enqueue_lapse_mails.and enqueue_suspension_mails([organization.id, admin.id, nil])
        expect(mapping.reload.attributes.slice('lapse_notice_sent_at', 'suspension_date')).to eq(record)
        expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
      end

      it 'dates the lapse from a lower license older than a skipped one, so it keeps the notice record and ' \
        'suspends', :aggregate_failures do
        admin = create(:admin)
        install_license(starts_at: 100.days.ago, expires_at: 3.days.ago, plan: License::STARTER_PLAN)
        install_license(starts_at: 50.days.ago, expires_at: 20.days.ago, plan: License::STARTER_PLAN)
        install_license(starts_at: 5.days.ago, expires_at: 1.year.from_now, plan: License::STARTER_PLAN)
        record = mapping.reload.attributes.slice('lapse_notice_sent_at', 'suspension_date')

        expect { execute }.to enqueue_lapse_mails.and enqueue_suspension_mails([organization.id, admin.id, nil])
        expect(mapping.reload.attributes.slice('lapse_notice_sent_at', 'suspension_date')).to eq(record)
        expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
      end

      it 'dates the lapse from a lower license that ended after the registry license expired, so it keeps the ' \
        'notice record and suspends', :aggregate_failures do
        admin = create(:admin)
        install_license(starts_at: 30.days.ago, expires_at: 8.days.ago, plan: License::STARTER_PLAN)
        install_license(starts_at: 5.days.ago, expires_at: 1.year.from_now, plan: License::STARTER_PLAN)
        record = mapping.reload.attributes.slice('lapse_notice_sent_at', 'suspension_date')

        expect { execute }.to enqueue_lapse_mails.and enqueue_suspension_mails([organization.id, admin.id, nil])
        expect(mapping.reload.attributes.slice('lapse_notice_sent_at', 'suspension_date')).to eq(record)
        expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
      end

      it 'dates the lapse from a lower license older than a counted one that overlaps it, so it keeps the ' \
        'notice record and suspends', :aggregate_failures do
        admin = create(:admin)
        install_license(starts_at: 100.days.ago, expires_at: 60.days.ago, plan: License::STARTER_PLAN)
        install_license(starts_at: 70.days.ago, expires_at: 3.days.ago, plan: License::STARTER_PLAN)
        install_license(starts_at: 5.days.ago, expires_at: 1.year.from_now, plan: License::STARTER_PLAN)
        # The lapse is 100 days ago, so the record belongs to it; a lapse dated 70 days ago would clear it.
        mapping.update!(lapse_notice_sent_at: 80.days.ago, suspension_date: 66.days.ago.to_date)
        record = mapping.reload.attributes.slice('lapse_notice_sent_at', 'suspension_date')

        expect { execute }.to enqueue_lapse_mails.and enqueue_suspension_mails([organization.id, admin.id, nil])
        expect(mapping.reload.attributes.slice('lapse_notice_sent_at', 'suspension_date')).to eq(record)
        expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
      end
    end

    context 'when the instance has no license that included the registry' do
      it 'makes no suspension call and counts the plan as unreadable', :aggregate_failures do
        install_license(starts_at: 1.year.ago, expires_at: 6.months.from_now, plan: License::STARTER_PLAN)
        stub_read(mapping, status: 'suspended', billing_entity_id: anchor_group.id)

        response = execute

        expect(suspension_calls).to be_empty
        expect(response.payload[:counts]).to include(unreadable_plan: 1)
      end
    end

    context 'when the license disappears during the run' do
      it 'suspends the namespace, because no license defines a grace period' do
        install_license(starts_at: 1.year.ago, expires_at: 30.days.ago)
        make_due
        license = License.current
        allow(::License).to receive(:current).and_return(license, nil)
        stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)

        execute

        expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
      end
    end

    context 'when the instance has no license' do
      it 'makes no suspension call, so it never lifts a suspension, and counts the plan as unreadable',
        :aggregate_failures do
        stub_read(mapping, status: 'suspended', billing_entity_id: anchor_group.id)

        response = execute

        expect(suspension_calls).to be_empty
        expect(mapping.reload.suspension_date).to be_nil
        expect(response.payload[:counts]).to include(unreadable_plan: 1)
      end
    end

    describe 'the plan-lapse notices' do
      it 'queues the lapse notice to each active instance administrator with no group, records it with the ' \
        'suspension date, and makes no suspend call', :aggregate_failures do
        admin, second_admin = create_list(:admin, 2)
        create(:admin, :blocked)
        create(:admin, :deactivated)
        create(:user)
        install_license(starts_at: 1.year.ago, expires_at: 20.days.ago)
        stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)

        expect { execute }.to enqueue_lapse_mails(
          [organization.id, admin.id, 14.days.from_now.to_date, nil],
          [organization.id, second_admin.id, 14.days.from_now.to_date, nil]
        )
        expect(mapping.reload.lapse_notice_sent_at).to eq(Time.current)
        expect(mapping.suspension_date).to eq(14.days.from_now.to_date)
        expect(suspension_calls).to be_empty
      end

      it 'queues no notice to a project bot or a service account that is an instance administrator',
        :aggregate_failures do
        admin = create(:admin)
        create(:admin, :project_bot)
        create(:admin, :service_account)
        install_license(starts_at: 1.year.ago, expires_at: 20.days.ago)
        stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)

        expect { execute }.to enqueue_lapse_mails([organization.id, admin.id, anything, nil])
        expect(mapping.reload.lapse_notice_sent_at).to eq(Time.current)
      end

      it 'queues the suspension notice to each instance administrator with no group in the run that ' \
        'suspends the namespace, and records it', :aggregate_failures do
        admin = create(:admin)
        install_license(starts_at: 1.year.ago, expires_at: 30.days.ago)
        make_due
        stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)

        expect { execute }.to enqueue_suspension_mails([organization.id, admin.id, nil])
        expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
        expect(mapping.reload.suspension_notice_sent_at).to eq(Time.current)
      end

      it 'reads the instance administrators once for two namespaces that lapse in the same run', :aggregate_failures do
        second_mapping = create(:artifact_registry_namespace_mapping, organization: create(:organization))
        create(:admin)
        install_license(starts_at: 1.year.ago, expires_at: 20.days.ago)
        stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)
        stub_read(second_mapping, status: 'active', billing_entity_id: anchor_group.id)

        recorder = nil
        expect { recorder = ActiveRecord::QueryRecorder.new { execute } }
          .to have_enqueued_mail(Notify, :artifact_registry_plan_lapsed_email).twice
        expect(recorder.log.count { |query| query.include?('FROM "users"') }).to eq(1)
      end

      it 'unsuspends a suspended namespace whose notice record is from an earlier lapse, and sends the lapse ' \
        'notice again with a new suspension date', :aggregate_failures do
        admin = create(:admin)
        install_license(starts_at: 1.year.ago, expires_at: 20.days.ago)
        mapping.update!(lapse_notice_sent_at: 30.days.ago, suspension_date: 16.days.ago.to_date,
          suspension_notice_sent_at: 16.days.ago)
        stub_read(mapping, status: 'suspended', billing_entity_id: anchor_group.id)

        expect { execute }.to enqueue_lapse_mails([organization.id, admin.id, 14.days.from_now.to_date, nil])
        expect(mapping.reload).to have_attributes(lapse_notice_sent_at: Time.current,
          suspension_date: 14.days.from_now.to_date, suspension_notice_sent_at: nil)
        expect(suspension_calls).to eq([[:unsuspend, mapping.ar_namespace_id]])
      end

      it 'sends no second lapse notice when a later lower license starts, and keeps the suspension date',
        :aggregate_failures do
        admin = create(:admin)
        # The registry license expires after the lower license starts, and the second lower license
        # starts after the registry license expires.
        install_license(starts_at: 1.year.ago, expires_at: 10.days.ago)
        install_license(starts_at: 20.days.ago, expires_at: 1.year.from_now, plan: License::STARTER_PLAN)
        stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)

        at_time(20.days.ago) do
          License.reset_current

          expect { execute }.to enqueue_lapse_mails([organization.id, admin.id, 14.days.from_now.to_date, nil])
        end

        record = mapping.reload.attributes.slice('lapse_notice_sent_at', 'suspension_date')

        install_license(starts_at: 5.days.ago, expires_at: 1.year.from_now, plan: License::STARTER_PLAN)
        # The namespace was suspended on the day its suspension date arrived, so the suspension notice went out then.
        mapping.update!(suspension_notice_sent_at: 6.days.ago)
        stub_read(mapping, status: 'suspended', billing_entity_id: anchor_group.id)

        expect { execute }.not_to have_enqueued_mail
        expect(mapping.reload.attributes.slice('lapse_notice_sent_at', 'suspension_date')).to eq(record)
        expect(suspension_calls).to be_empty
      end

      it 'sends no second lapse notice when a later lower license follows one installed later on the registry ' \
        'license start day, and keeps the suspension date', :aggregate_failures do
        admin = create(:admin)
        starts_at = 20.days.ago.to_date
        at_time(20.days.ago) { install_license(starts_at: starts_at, expires_at: 1.year.from_now) }
        install_license(starts_at: starts_at, expires_at: 1.year.from_now, plan: License::STARTER_PLAN)
        stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)

        at_time(20.days.ago) do
          License.reset_current

          expect { execute }.to enqueue_lapse_mails([organization.id, admin.id, 14.days.from_now.to_date, nil])
        end

        record = mapping.reload.attributes.slice('lapse_notice_sent_at', 'suspension_date')

        install_license(starts_at: 15.days.ago, expires_at: 1.year.from_now, plan: License::STARTER_PLAN)
        mapping.update!(suspension_notice_sent_at: 6.days.ago)
        stub_read(mapping, status: 'suspended', billing_entity_id: anchor_group.id)

        expect { execute }.not_to have_enqueued_mail
        expect(mapping.reload.attributes.slice('lapse_notice_sent_at', 'suspension_date')).to eq(record)
        expect(record['suspension_date']).to eq(starts_at + 14.days)
        expect(suspension_calls).to be_empty
      end

      it 'sends no lapse notice again on a later run in a zone east of UTC', :aggregate_failures do
        admin = create(:admin)
        expiry = 20.days.from_now.to_date
        install_license(starts_at: 1.year.ago, expires_at: expiry)
        install_license(starts_at: expiry, expires_at: 1.year.from_now, plan: License::STARTER_PLAN)
        stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)

        Time.use_zone('Australia/Brisbane') do
          # The zone is east of UTC, so the lower license starts on the expiry date while the run
          # still sits on the evening before it.
          at_time(expiry.prev_day.in_time_zone('UTC') + 23.hours) do
            License.reset_current

            expect { execute }.to enqueue_lapse_mails([organization.id, admin.id, anything, nil])
          end

          record = mapping.reload.attributes.slice('lapse_notice_sent_at', 'suspension_date')

          at_time(expiry.in_time_zone('UTC') + 30.minutes) do
            License.reset_current

            expect { execute }.not_to have_enqueued_mail
            expect(mapping.reload.attributes.slice('lapse_notice_sent_at', 'suspension_date')).to eq(record)
          end
        end
      end
    end

    describe 'the usage-limit block' do
      before do
        install_license(starts_at: 1.year.ago, expires_at: 6.months.from_now)
      end

      where(:status) { %w[active limit_blocked] }

      with_them do
        it 'makes no resolve call and no limit_block call in a run', :aggregate_failures do
          stub_read(mapping, status: status, billing_entity_id: anchor_group.id)

          execute

          expect(condition_calls(:resolve)).to be_empty
          expect(condition_calls(:limit_block)).to be_empty
        end

        it 'makes no resolve call and no limit call in a lift sweep', :aggregate_failures do
          mapping.update!(limit_block_recorded_at: 2.hours.ago)
          stub_read(mapping, status: status, billing_entity_id: anchor_group.id)

          execute(:sweep)

          expect(condition_calls(:resolve)).to be_empty
          expect(limit_calls).to be_empty
        end
      end
    end

    describe 'the overage-terms block of the instance' do
      let(:resolve_verdict) { verdict(:blocked, status: 402, block_reason: 'overage_terms_not_accepted') }

      before do
        allow(resolver).to receive(:resolve) do |root_namespace_id: nil|
          calls << [:resolve, root_namespace_id]
          resolve_verdict
        end
      end

      def install_license_of_kind(trait, plan: License::PREMIUM_PLAN, expires_at: 6.months.from_now)
        data = build(:gitlab_license, trait, plan: plan,
          starts_at: 1.year.ago.to_date, expires_at: expires_at.to_date).export
        License.new(data: data).save!(validate: false)
        License.reset_current
      end

      def create_mapping
        create(:artifact_registry_namespace_mapping, organization: create(:organization))
      end

      context 'with an online cloud license' do
        before do
          install_license_of_kind(:online)
        end

        it 'makes one resolve request for the instance and limit-blocks every namespace with a usable anchor',
          :aggregate_failures do
          second_mapping = create_mapping
          third_mapping = create_mapping
          stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)
          stub_read(second_mapping, status: 'active', billing_entity_id: non_existing_record_id)
          stub_read(third_mapping, status: 'active', billing_entity_type: nil, billing_entity_id: nil)

          execute

          expect(condition_calls(:resolve)).to eq([nil])
          expect(condition_calls(:limit_block))
            .to contain_exactly(mapping.ar_namespace_id, second_mapping.ar_namespace_id)
        end

        it 'still makes the one resolve request when no namespace has a usable anchor, and makes no limit call',
          :aggregate_failures do
          stub_read(mapping, status: 'active', billing_entity_type: nil, billing_entity_id: nil)

          response = execute

          expect(condition_calls(:resolve)).to eq([nil])
          expect(limit_calls).to be_empty
          expect(response.payload[:counts]).to include(unusable_billing_anchor: 1)
        end

        it 'makes no limit call for a namespace that already reports limit_blocked', :aggregate_failures do
          stub_read(mapping, status: 'limit_blocked', billing_entity_id: anchor_group.id)

          execute

          expect(condition_calls(:resolve)).to eq([nil])
          expect(limit_calls).to be_empty
        end

        context 'when the run read no namespace' do
          it 'makes no resolve request when no namespace resolves' do
            allow(client).to receive(:namespace).and_return(nil)

            execute

            expect(condition_calls(:resolve)).to be_empty
          end

          it 'makes no resolve request when every namespace read fails' do
            allow(client).to receive(:namespace)
              .and_raise(ArtifactRegistry::Client::UnavailableError.new('read failed', status: 503))

            execute

            expect(condition_calls(:resolve)).to be_empty
          end
        end

        context 'with an allowed verdict' do
          let(:resolve_verdict) { verdict(:allowed, status: 200) }

          it 'lifts the limit block in a run', :aggregate_failures do
            stub_read(mapping, status: 'limit_blocked', billing_entity_id: anchor_group.id)

            execute

            expect(condition_calls(:resolve)).to eq([nil])
            expect(condition_calls(:unlimit_block)).to eq([mapping.ar_namespace_id])
          end

          it 'lifts the limit block in a lift sweep, with one resolve request for the instance', :aggregate_failures do
            second_mapping = create_mapping
            third_mapping = create_mapping
            [mapping, second_mapping, third_mapping].each do |target|
              target.update!(limit_block_recorded_at: 2.hours.ago)
            end
            stub_read(mapping, status: 'limit_blocked', billing_entity_id: anchor_group.id)
            stub_read(second_mapping, status: 'limit_blocked', billing_entity_id: anchor_group.id)
            stub_read(third_mapping, status: 'active', billing_entity_id: anchor_group.id)

            execute(:sweep)

            expect(condition_calls(:resolve)).to eq([nil])
            expect(condition_calls(:unlimit_block))
              .to contain_exactly(mapping.ar_namespace_id, second_mapping.ar_namespace_id)
          end
        end

        it 'makes no limit call in a lift sweep on a blocked verdict', :aggregate_failures do
          mapping.update!(limit_block_recorded_at: 2.hours.ago)
          stub_read(mapping, status: 'limit_blocked', billing_entity_id: anchor_group.id)

          execute(:sweep)

          expect(condition_calls(:resolve)).to eq([nil])
          expect(limit_calls).to be_empty
        end

        it 'makes no resolve request in a lift sweep while no namespace reports limit_blocked' do
          mapping.update!(limit_block_recorded_at: 2.hours.ago)
          stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)

          execute(:sweep)

          expect(calls).to be_empty
        end

        context 'with an unknown verdict' do
          where(:status, :block_reason, :reason_label, :alerting) do
            402 | 'usage_not_allowed' | 'usage_not_allowed' | false
            401 | nil                 | ''                  | false
            402 | 'license_revoked'   | 'license_revoked'   | false
            402 | 'instance_blocked'  | 'instance_blocked'  | false
            402 | 'resolution_error'  | 'resolution_error'  | true
            503 | nil                 | ''                  | true
            nil | nil                 | ''                  | true
          end

          with_them do
            let(:resolve_verdict) do
              verdict(:unknown, status: status, block_reason: block_reason, alerting: alerting)
            end

            it 'sets and lifts nothing, and counts the answer by status and reason', :aggregate_failures do
              second_mapping = create_mapping
              stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)
              stub_read(second_mapping, status: 'limit_blocked', billing_entity_id: anchor_group.id)

              execute

              expect(condition_calls(:resolve)).to eq([nil])
              expect(limit_calls).to be_empty
              expect(unknown_counter).to have_received(:increment).once
                .with(hash_including(mode: 'run', status: status.to_s, block_reason: reason_label))
              expect(run_counter).to have_received(:increment).with(faulted: alerting.to_s)
            end
          end
        end

        it 'does not check the usage-limit flag', :aggregate_failures do
          stub_feature_flags(artifact_registry_usage_limit_block: false)
          second_mapping = create_mapping
          stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)
          stub_read(second_mapping, status: 'limit_blocked', billing_entity_id: anchor_group.id)

          execute

          expect(condition_calls(:resolve)).to eq([nil])
          expect(condition_calls(:limit_block)).to eq([mapping.ar_namespace_id])
          expect(condition_calls(:unlimit_block)).to be_empty
        end

        it 'still makes the resolve call and the limit call with the driver flag off', :aggregate_failures do
          stub_feature_flags(artifact_registry_billing_state_driver: false)
          stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)

          execute

          expect(condition_calls(:resolve)).to eq([nil])
          expect(condition_calls(:limit_block)).to eq([mapping.ar_namespace_id])
        end

        context 'when the instance terms flag is off' do
          before do
            stub_feature_flags(artifact_registry_instance_terms_block: false)
          end

          it 'makes no resolve call in a run and lifts every limit block, whatever the anchor holds',
            :aggregate_failures do
            second_mapping = create_mapping
            third_mapping = create_mapping
            stub_read(mapping, status: 'limit_blocked', billing_entity_id: anchor_group.id)
            stub_read(second_mapping, status: 'limit_blocked', billing_entity_type: nil, billing_entity_id: nil)
            stub_read(third_mapping, status: 'active', billing_entity_id: anchor_group.id)

            execute

            expect(condition_calls(:resolve)).to be_empty
            expect(condition_calls(:limit_block)).to be_empty
            expect(condition_calls(:unlimit_block))
              .to contain_exactly(mapping.ar_namespace_id, second_mapping.ar_namespace_id)
          end

          it 'makes no resolve call and no limit call in a lift sweep' do
            mapping.update!(limit_block_recorded_at: 2.hours.ago)
            stub_read(mapping, status: 'limit_blocked', billing_entity_id: anchor_group.id)

            execute(:sweep)

            expect(calls).to be_empty
          end
        end
      end

      context 'with an online cloud license that lapsed past its grace period' do
        let(:resolve_verdict) { verdict(:unknown, status: 503, alerting: true) }

        before do
          install_license_of_kind(:online, expires_at: 30.days.ago)
          make_due
        end

        it 'still suspends when the verdict is unknown', :aggregate_failures do
          stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)

          execute

          expect(condition_calls(:suspend)).to eq([mapping.ar_namespace_id])
          expect(condition_calls(:resolve)).to eq([nil])
          expect(limit_calls).to be_empty
        end
      end

      context 'with an online cloud license whose plan never included the registry' do
        before do
          install_license_of_kind(:online, plan: License::STARTER_PLAN)
        end

        it 'still reconciles the limit block, and counts the plan as unreadable', :aggregate_failures do
          stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)

          response = execute

          expect(suspension_calls).to be_empty
          expect(condition_calls(:limit_block)).to eq([mapping.ar_namespace_id])
          expect(response.payload[:counts]).to include(unreadable_plan: 1)
        end
      end

      context 'with a license that is not connected' do
        where(:license_trait) { %i[offline legacy] }

        with_them do
          before do
            install_license_of_kind(license_trait)
          end

          it 'makes no resolve call and no limit_block call in a run, and lifts every limit block, ' \
            'whatever the anchor holds', :aggregate_failures do
            second_mapping = create_mapping
            third_mapping = create_mapping
            stub_read(mapping, status: 'limit_blocked', billing_entity_id: anchor_group.id)
            stub_read(second_mapping, status: 'limit_blocked', billing_entity_type: nil, billing_entity_id: nil)
            stub_read(third_mapping, status: 'active', billing_entity_id: anchor_group.id)

            execute

            expect(condition_calls(:resolve)).to be_empty
            expect(condition_calls(:limit_block)).to be_empty
            expect(condition_calls(:unlimit_block))
              .to contain_exactly(mapping.ar_namespace_id, second_mapping.ar_namespace_id)
          end

          it 'makes no resolve call and no limit call in a lift sweep' do
            mapping.update!(limit_block_recorded_at: 2.hours.ago)
            stub_read(mapping, status: 'limit_blocked', billing_entity_id: anchor_group.id)

            execute(:sweep)

            expect(calls).to be_empty
          end
        end
      end

      context 'with no license' do
        it 'makes no resolve call and no limit call of either kind in a run or a lift sweep' do
          mapping.update!(limit_block_recorded_at: 2.hours.ago)
          stub_read(mapping, status: 'limit_blocked', billing_entity_id: anchor_group.id)

          execute
          execute(:sweep)

          expect(calls).to be_empty
        end

        it 'lifts a limit block in a run with the instance terms flag off', :aggregate_failures do
          stub_feature_flags(artifact_registry_instance_terms_block: false)
          stub_read(mapping, status: 'limit_blocked', billing_entity_id: anchor_group.id)

          execute

          expect(condition_calls(:resolve)).to be_empty
          expect(condition_calls(:unlimit_block)).to eq([mapping.ar_namespace_id])
        end
      end

      describe 'the recorded limit block' do
        def record_block(target = mapping)
          target.update!(limit_block_recorded_at: 2.hours.ago)
        end

        def recorded_at(target = mapping)
          target.reload.limit_block_recorded_at
        end

        context 'with an online cloud license' do
          before do
            install_license_of_kind(:online)
          end

          it 'records the block that the overage-terms answer sets', :aggregate_failures do
            stub_read(mapping, status: 'active', billing_entity_id: anchor_group.id)

            execute

            expect(condition_calls(:limit_block)).to eq([mapping.ar_namespace_id])
            expect(recorded_at).to be_like_time(Time.current)
          end

          it 'clears the record after a run lifts the block with the instance terms flag off', :aggregate_failures do
            stub_feature_flags(artifact_registry_instance_terms_block: false)
            record_block
            stub_read(mapping, status: 'limit_blocked', billing_entity_id: anchor_group.id)

            execute

            expect(condition_calls(:unlimit_block)).to eq([mapping.ar_namespace_id])
            expect(recorded_at).to be_nil
          end

          context 'with an allowed verdict' do
            let(:resolve_verdict) { verdict(:allowed, status: 200) }

            it 'reads only the mappings that carry a record in a lift sweep, and lifts and clears them',
              :aggregate_failures do
              unrecorded_mapping = create_mapping
              record_block
              stub_read(mapping, status: 'limit_blocked', billing_entity_id: anchor_group.id)
              stub_read(unrecorded_mapping, status: 'limit_blocked', billing_entity_id: anchor_group.id)

              execute(:sweep)

              expect(client).not_to have_received(:namespace).with(uuid: unrecorded_mapping.ar_namespace_id)
              expect(condition_calls(:resolve)).to eq([nil])
              expect(condition_calls(:unlimit_block)).to eq([mapping.ar_namespace_id])
              expect(recorded_at).to be_nil
            end

            it 'makes no registry read and no resolve request in a lift sweep when no mapping carries a record',
              :aggregate_failures do
              stub_read(mapping, status: 'limit_blocked', billing_entity_id: anchor_group.id)

              execute(:sweep)

              expect(client).not_to have_received(:namespace)
              expect(calls).to be_empty
            end
          end
        end

        context 'with a license that is not connected' do
          where(:license_trait) { %i[offline legacy] }

          with_them do
            before do
              install_license_of_kind(license_trait)
            end

            it 'clears the record after a run lifts the block', :aggregate_failures do
              record_block
              stub_read(mapping, status: 'limit_blocked', billing_entity_id: anchor_group.id)

              execute

              expect(condition_calls(:unlimit_block)).to eq([mapping.ar_namespace_id])
              expect(recorded_at).to be_nil
            end
          end
        end
      end
    end
  end
end
