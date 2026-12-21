# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::FlowTriggers::RevokeAutonomousAccountAccessWorker, feature_category: :dap_triggers do
  include_context 'with scheduled triggers available'

  let_it_be(:user) { create(:user) }
  let_it_be(:project) { create(:project, :in_group) }
  let_it_be(:account) { create(:service_account, composite_identity_enforced: false, developer_of: project) }

  describe '.bulk_perform_for' do
    it 'queues one job for each account and project, in spread out batches' do
      expect(described_class).to receive(:bulk_perform_in)
        .with(1.second, [[user.id, account.id, project.id]], batch_size: 100, batch_delay: 30.seconds)

      described_class.bulk_perform_for(user.id, [[account.id, project.id], [account.id, project.id]])
    end

    it 'queues nothing when there are no accounts' do
      expect(described_class).not_to receive(:bulk_perform_in)

      described_class.bulk_perform_for(user.id, [])
    end
  end

  describe '.revoke_after_commit' do
    let(:item_consumer_id) { non_existing_record_id }

    subject(:revoke_after_commit) do
      described_class.revoke_after_commit(user.id, Ai::Catalog::ItemConsumer.id_in(item_consumer_id))
    end

    context 'when a trigger of the consumers has an autonomous account' do
      let(:item_consumer_id) do
        create(:ai_flow_trigger, :autonomous, project: project, autonomous_service_account: account)
          .ai_catalog_item_consumer_id
      end

      it 'queues revoking the account after the transaction commits' do
        expect(described_class).to receive(:bulk_perform_for).with(user.id, [[account.id, project.id]])

        ApplicationRecord.transaction { revoke_after_commit }
      end

      it 'queues nothing when the transaction rolls back' do
        expect(described_class).not_to receive(:bulk_perform_for)

        ApplicationRecord.transaction do
          revoke_after_commit
          raise ActiveRecord::Rollback
        end
      end
    end

    it 'queues nothing when no trigger has an autonomous account' do
      expect(described_class).not_to receive(:bulk_perform_for)

      revoke_after_commit
    end
  end

  describe '#perform' do
    let(:job_args) { [user.id, account.id, project.id] }

    it_behaves_like 'an idempotent worker' do
      it 'removes the project membership of the account' do
        perform_idempotent_work

        expect(project.member(account)).to be_nil
      end
    end

    it 'keeps the membership when a trigger in the project still uses the account' do
      create(:ai_flow_trigger, :autonomous, project: project, autonomous_service_account: account)

      described_class.new.perform(*job_args)

      expect(project.member(account)).to be_present
    end

    context 'without a user' do
      where(:current_user_id) { [nil, non_existing_record_id] }

      with_them do
        it 'removes the project membership of the account as the system' do
          described_class.new.perform(current_user_id, account.id, project.id)

          expect(project.member(account)).to be_nil
        end
      end
    end

    it 'does nothing when the project no longer exists' do
      expect(::Ai::ServiceAccountMemberRemoveService).not_to receive(:new)

      described_class.new.perform(user.id, account.id, non_existing_record_id)
    end

    it 'does nothing when the account no longer exists' do
      expect(::Ai::ServiceAccountMemberRemoveService).not_to receive(:new)

      described_class.new.perform(user.id, non_existing_record_id, project.id)
    end

    it 'raises when the revocation fails, so the job is retried' do
      allow_next_instance_of(Ai::FlowTriggers::RevokeAutonomousAccountAccessService) do |service|
        allow(service).to receive(:execute).and_return(ServiceResponse.error(message: 'revocation failed'))
      end

      expect { described_class.new.perform(*job_args) }
        .to raise_error(described_class::RevocationError, 'revocation failed')
    end
  end
end
